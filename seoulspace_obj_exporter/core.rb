# frozen_string_literal: true
# encoding: UTF-8

require 'sketchup.rb'

module SeoulSpaceObjExporter
  ROOT_PATH = __dir__ unless const_defined?(:ROOT_PATH, false)

  require_relative 'floor_name'
  require_relative 'model_scanner'
  require_relative 'export_plan'
  require_relative 'batch_exporter'
  require_relative 'ui/review_dialog'
  require_relative 'ui/export_progress_dialog'

  class << self
    def show_dialog
      if @progress_dialog&.visible?
        @progress_dialog&.bring_to_front
        return
      end

      @scan_result = ModelScanner.new(Sketchup.active_model).scan
      review_dialog.show(@scan_result)
    rescue StandardError => error
      report_error('모델 검사', error)
    end

    def refresh_review
      @scan_result = ModelScanner.new(Sketchup.active_model).scan
      review_dialog.refresh(@scan_result)
    rescue StandardError => error
      review_dialog.show_error("모델을 다시 검사하지 못했습니다: #{error.message}")
    end

    def start_export(selected_ids)
      return if @batch_exporter&.busy?

      directory = ::UI.select_directory(title: 'SeoulSpace OBJ 저장 폴더 선택')
      return review_dialog.export_cancelled if directory.nil? || directory.empty?

      plan = ExportPlan.build(@scan_result, selected_ids, directory)
      return review_dialog.show_error('선택된 내보내기 항목이 없습니다.') if plan.empty?
      return review_dialog.export_cancelled('기존 파일 덮어쓰기를 취소했습니다.') unless overwrite_confirmed?(plan)

      @export_directory = plan.directory
      @progress_dialog = UI::ExportProgressDialog.new(self)
      @batch_exporter = BatchExporter.new(
        model: Sketchup.active_model,
        plan: plan,
        progress: @progress_dialog
      )
      @progress_dialog.on_ready do
        @batch_exporter.start
      end
      review_dialog.close
      @progress_dialog.show(plan)
    rescue StandardError => error
      review_dialog.show_error("OBJ 내보내기를 시작하지 못했습니다: #{error.message}")
      puts "[SeoulSpaceObjExporter] #{error.class}: #{error.message}\n#{error.backtrace&.join("\n")}"
    end

    def open_export_folder
      return unless @export_directory && Dir.exist?(@export_directory)

      ::UI.openURL(file_url(@export_directory))
    rescue StandardError => error
      report_error('폴더 열기', error)
    end

    def register_ui
      return if @ui_registered

      command = ::UI::Command.new('SeoulSpace_obj_Exporter') { show_dialog }
      command.tooltip = 'SeoulSpace OBJ Exporter'
      command.status_bar_text = 'BoundingBox, 구조물, RM 구역을 OBJ로 일괄 내보냅니다.'
      icon_path = File.join(__dir__, 'icons', 'export_obj.svg')
      if File.exist?(icon_path)
        command.small_icon = icon_path
        command.large_icon = icon_path
      end

      ::UI.menu('Extensions').add_item(command)
      toolbar = ::UI::Toolbar.new('SeoulSpace OBJ Exporter')
      toolbar.add_item(command)
      toolbar.restore
      @ui_registered = true
    end

    private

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

  register_ui
end
