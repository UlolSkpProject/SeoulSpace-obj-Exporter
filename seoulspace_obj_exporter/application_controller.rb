# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class ApplicationController
    ROOT_ROLES = %i[bounding_box modeling rm].freeze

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
      @root_model = nil
      @root_groups = {}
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

    def root_group_options(role)
      key = normalize_root_role(role)
      unless key
        return review_dialog.show_root_group_options(
          role: role.to_s, options: [], selected_id: nil,
          message: '지정할 Group 역할을 확인할 수 없습니다.'
        )
      end

      invalidate_root_groups
      selected = @root_groups[key]
      options = available_root_groups.map do |entity|
        name = entity.respond_to?(:name) ? entity.name.to_s.strip : ''
        {
          id: entity.persistent_id.to_s,
          name: name.empty? ? '(이름 없음)' : name,
          selected: entity.equal?(selected)
        }
      end
      review_dialog.show_root_group_options(
        role: key.to_s,
        options: options,
        selected_id: selected&.persistent_id&.to_s
      )
    rescue StandardError => error
      review_dialog.show_root_group_options(
        role: role.to_s, options: [], selected_id: nil,
        message: "최상위 Group 목록을 확인하지 못했습니다. #{error.message}"
      )
    end

    def select_root_group(role, entity_id)
      key = normalize_root_role(role)
      return review_dialog.show_error('지정할 Group 역할을 확인할 수 없습니다.') unless key

      invalidate_root_groups
      if entity_id.to_s.empty?
        @root_groups.delete(key)
      else
        target = find_top_level_group(entity_id)
        return review_dialog.show_error('선택한 최상위 Group을 찾을 수 없습니다.') unless target

        if key != :rm
          other_key = key == :bounding_box ? :modeling : :bounding_box
          if @root_groups[other_key].equal?(target)
            return review_dialog.show_error('Bounding Box와 모델링에는 서로 다른 최상위 Group을 지정하세요.')
          end
        end

        @root_model = model
        @root_groups[key] = target
      end

      rescan
      review_dialog.render_review(review_payload)
    rescue StandardError => error
      review_dialog.show_error("최상위 Group을 지정하지 못했습니다. #{error.message}")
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
      floors = current_settings.floor_names.payload
      exclusions = current_settings.excluded_elements.payload
      case section.to_s
      when 'export'
        options = values
      when 'floors'
        floors = fetch_value(values, :floor_names) || values
      when 'exclusions'
        exclusions = fetch_value(values, :excluded_elements) || values
      else
        raise "알 수 없는 설정 영역: #{section}"
      end
      ExtensionSettings.new(
        export_options: options,
        floor_names: floors,
        excluded_elements: exclusions
      )
    end

    def fetch_value(hash, key)
      hash[key] || hash[key.to_s]
    end

    def rescan
      scanner = ModelScanner.new(
        model,
        roots: valid_root_groups,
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
        floor_setting_sections: floor_setting_sections,
        root_groups: root_group_payload,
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

    def floor_setting_sections
      [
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

    def normalize_root_role(role)
      key = role.to_s.to_sym
      ROOT_ROLES.include?(key) ? key : nil
    end

    def invalidate_root_groups
      current_model = model
      if @root_model && !@root_model.equal?(current_model)
        @root_groups.clear
        @root_model = nil
        return
      end

      available = available_root_groups
      @root_groups.delete_if { |_role, entity| !available.include?(entity) }
    end

    def valid_root_groups
      invalidate_root_groups
      @root_groups.dup
    end

    def available_root_groups
      current_model = model
      return [] unless current_model && current_model.respond_to?(:entities)

      current_model.entities.to_a.select do |entity|
        entity.is_a?(Sketchup::Group) && (!entity.respond_to?(:valid?) || entity.valid?)
      end
    end

    def find_top_level_group(entity_id)
      current_model = model
      return nil unless current_model

      entity = if current_model.respond_to?(:find_entity_by_persistent_id)
                 current_model.find_entity_by_persistent_id(entity_id.to_i)
               else
                 available_root_groups.find { |candidate| candidate.persistent_id.to_s == entity_id.to_s }
               end
      available_root_groups.include?(entity) ? entity : nil
    end

    def root_group_payload
      selected = valid_root_groups
      {
        options: available_root_groups.map do |entity|
          name = entity.respond_to?(:name) ? entity.name.to_s.strip : ''
          {
            id: entity.persistent_id.to_s,
            name: name.empty? ? '(이름 없음)' : name
          }
        end,
        selected: ROOT_ROLES.each_with_object({}) do |role, result|
          entity = selected[role]
          result[role] = entity.persistent_id.to_s if entity
        end
      }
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
