# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class ApplicationController
    attr_reader :scan_token

    def initialize(model_provider: -> { Sketchup.active_model }, storage: Sketchup)
      @model_provider = model_provider
      @storage = storage
      @scan_sequence = 0
      @settings = nil
      @scan_result = nil
      @scan_query = nil
      @review_dialog = nil
      @progress_dialog = nil
      @batch_exporter = nil
      @export_directory = nil
    end

    def show_dialog
      if @progress_dialog&.visible?
        @progress_dialog.bring_to_front
        return
      end
      return if @batch_exporter&.busy?

      rescan
      review_dialog.show(review_payload)
    rescue StandardError => error
      report_error('모델 검사', error)
    end

    def refresh_review
      rescan
      review_dialog.render_review(review_payload)
    rescue StandardError => error
      review_dialog.show_error("모델을 다시 검사하지 못했습니다. #{error.message}")
    end

    def update_settings(section, raw_values)
      @settings = settings_for_update(section, raw_values).save(@storage)
      rescan
      review_dialog.render_review(review_payload)
    rescue StandardError => error
      review_dialog.show_error("설정을 저장하지 못했습니다. #{error.message}")
    end

    def resolve_selection(token, revision, checked_ids)
      payload = if valid_scan_token?(token)
                  selection_payload(resolve(checked_ids), revision)
                else
                  invalid_selection_payload(token, revision)
                end
      review_dialog.apply_selection_resolution(payload)
    rescue StandardError => error
      review_dialog.show_error("선택 항목을 계산하지 못했습니다. #{error.message}")
    end

    def start_export(token, checked_ids)
      return if @batch_exporter&.busy?
      return review_dialog.show_error('모델이 변경되었습니다. 새로고침 후 다시 시도하세요.') unless valid_scan_token?(token)

      selection = resolve(checked_ids)
      directory = ::UI.select_directory(title: 'SeoulSpace OBJ Exporter 저장 폴더 선택')
      return review_dialog.export_cancelled if directory.nil? || directory.empty?

      plan = ExportPlan.build(selection, directory)
      return review_dialog.show_error('선택된 내보내기 항목이 없습니다.') if plan.empty?
      return review_dialog.export_cancelled('기존 파일 덮어쓰기를 취소했습니다.') unless overwrite_confirmed?(plan)

      @export_directory = plan.directory
      @progress_dialog = UI::ExportProgressDialog.new(self)
      @batch_exporter = BatchExporter.new(
        model: model, plan: plan, progress: @progress_dialog,
        export_options: current_settings.export_options,
        excluded_elements: current_settings.excluded_elements
      )
      @progress_dialog.on_ready { @batch_exporter.start }
      review_dialog.close
      @progress_dialog.show(plan)
    rescue StandardError => error
      review_dialog.show_error("OBJ 내보내기를 시작하지 못했습니다. #{error.message}")
      puts "[SeoulSpaceObjExporter] #{error.class}: #{error.message}\n#{error.backtrace&.join("\n")}"
    end

    def open_export_folder
      return unless @export_directory && Dir.exist?(@export_directory)

      ::UI.openURL(file_url(@export_directory))
    rescue StandardError => error
      report_error('폴더 열기', error)
    end

    def cancel_export
      cancelled = @batch_exporter&.cancel == true
      @progress_dialog&.cancel_requested if cancelled
      cancelled
    end

    private

    def model
      @model_provider.call
    end

    def current_settings
      @settings ||= ExtensionSettings.load(@storage)
    end

    def settings_for_update(section, raw_values)
      values = raw_values.respond_to?(:each_pair) ? raw_values : {}
      options = current_settings.export_options.payload
      aliases = current_settings.group_aliases.payload
      floors = current_settings.floor_names.payload
      exclusions = current_settings.excluded_elements.payload
      case section.to_s
      when 'export'
        options = values
      when 'groups'
        aliases = fetch_value(values, :group_aliases) || aliases
        floors = fetch_value(values, :floor_names) || floors
      when 'exclusions'
        exclusions = fetch_value(values, :excluded_elements) || values
      else
        raise "알 수 없는 설정 영역: #{section}"
      end
      ExtensionSettings.new(
        export_options: options, group_aliases: aliases,
        floor_names: floors, excluded_elements: exclusions
      )
    end

    def fetch_value(hash, key)
      hash[key] || hash[key.to_s]
    end

    def rescan
      scanner = ModelScanner.new(
        model,
        group_aliases: current_settings.group_aliases,
        floor_names: current_settings.floor_names,
        excluded_elements: current_settings.excluded_elements
      )
      @scan_result = scanner.scan
      @scan_query = scanner.query
      @scan_sequence += 1
      @scan_token = "scan-#{@scan_sequence}"
    end

    def review_payload
      ScanPresenter.new(@scan_result, @scan_query).payload.merge(
        current_settings.review_payload,
        ExtensionSettings.defaults_payload,
        scan_token: scan_token,
        sections: review_sections,
        group_setting_sections: group_setting_sections,
        warning: settings_warning
      )
    end

    def settings_warning
      return nil unless current_settings.settings_warning

      '기존 설정을 자동으로 업데이트하지 못했습니다. 설정을 적용하면 다시 저장합니다.'
    end

    def review_sections
      [
        { key: 'bounding_box', label: 'Bounding Box', container_id: 'bounding-box-list', payload_key: 'bounding_boxes' },
        { key: 'structure', label: 'Modeling', container_id: 'structure-list', payload_key: 'structures' },
        { key: 'rm', label: 'RM', container_id: 'rm-list', payload_key: 'rm_floors' }
      ]
    end

    def group_setting_sections
      [
        { key: 'bounding_box', label: 'Bounding Box', floors: [] },
        {
          key: 'modeling', label: '모델링',
          floors: [
            { key: 'modeling_ground', label: '지상', placeholder: '예: F01' },
            { key: 'modeling_basement', label: '지하', placeholder: '예: B01' }
          ]
        },
        {
          key: 'rm', label: 'RM',
          floors: [
            { key: 'rm_ground', label: '지상', placeholder: '예: 01F RM' },
            { key: 'rm_basement', label: '지하', placeholder: '예: B01 RM' }
          ]
        }
      ]
    end

    def resolve(checked_ids)
      SelectionResolver.new(@scan_result).resolve(checked_ids)
    end

    def selection_payload(selection, revision)
      summary = ExportPlan.summary_for(selection)
      {
        valid: true,
        scan_token: scan_token,
        revision: revision.to_i,
        frontier_ids: selection.frontier_ids,
        root_summaries: selection.root_summaries,
        summary: summary,
        export_enabled: summary[:total].positive?
      }
    end

    def invalid_selection_payload(token, revision)
      {
        valid: false,
        scan_token: token.to_s,
        revision: revision.to_i,
        frontier_ids: [],
        root_summaries: {},
        summary: { bounding_box_count: 0, structure_count: 0, rm_zone_count: 0, total: 0 },
        export_enabled: false
      }
    end

    def valid_scan_token?(token)
      @scan_result && token.to_s == scan_token
    end

    def review_dialog
      @review_dialog ||= UI::ReviewDialog.new(self)
    end

    def overwrite_confirmed?(plan)
      existing = plan.existing_paths
      return true if existing.empty?

      message = "저장 폴더에 같은 이름의 OBJ 파일 #{existing.length}개가 있습니다.\n덮어쓰시겠습니까?"
      ::UI.messagebox(message, MB_YESNO) == IDYES
    end

    def file_url(path)
      escaped = path.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23')
      "file:///#{escaped}"
    end

    def report_error(action, error)
      puts "[SeoulSpaceObjExporter] #{action} failed: #{error.class}: #{error.message}"
      ::UI.messagebox("#{action} 중 오류가 발생했습니다.\n#{error.message}")
    end
  end
end
