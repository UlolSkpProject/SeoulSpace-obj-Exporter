# frozen_string_literal: true
# encoding: UTF-8

require 'json'

module SeoulSpaceObjExporter
  module UI
    class ExportProgressDialog
      STAGES = [
        [:bounding_box, 'Bounding Box'],
        [:structure, '구조물'],
        [:rm, 'RM 구역']
      ].freeze

      WIDTH = 430
      HEIGHT = 360
      MIN_HEIGHT = 280
      MAX_HEIGHT = 520
      TITLE_BAR_FALLBACK = 38

      def initialize(controller)
        @controller = controller
        @dialog = nil
        @plan = nil
        @dom_ready = false
        @visual_ready = false
        @pending_scripts = []
        @statuses = {}
        @stage_totals = {}
        @stage_completed = Hash.new(0)
        @stage_failed = Hash.new(false)
        @running = false
        @ready_callback = nil
      end

      def show(plan)
        reset_state(plan)
        dialog.set_file(File.join(__dir__, 'export_progress', 'index.html'))
        dialog.show
        dialog.set_size(WIDTH, HEIGHT)
      end

      def on_ready(&block)
        @ready_callback = block
        block.call if @visual_ready && block
      end

      def begin_export(plan)
        @running = true
        @plan = plan
        STAGES.each do |key, _label|
          set_status(key, @stage_totals.fetch(key, 0).zero? ? 'complete' : 'pending')
        end
        execute_or_queue("setRunning(true);")
      end

      def job_running(index, job)
        set_status(job.stage, 'running')
        execute_or_queue(
          "setJobRunning(#{JSON.generate(job_payload(index, job))});"
        )
      end

      def job_complete(index, job)
        @stage_completed[job.stage] += 1
        execute_or_queue(
          "setJobComplete(#{JSON.generate(job_payload(index, job))});"
        )
        settle_stage(job.stage)
      end

      def job_exporting(index, job)
        execute_or_queue(
          "setJobExporting(#{JSON.generate(job_payload(index, job))});"
        )
      end

      def job_failed(index, job, message)
        @stage_completed[job.stage] += 1
        @stage_failed[job.stage] = true
        payload = job_payload(index, job).merge(error: message.to_s)
        execute_or_queue("setJobFailed(#{JSON.generate(payload)});")
        settle_stage(job.stage)
      end

      def job_cancelled(index, job)
        execute_or_queue(
          "setJobCancelled(#{JSON.generate(job_payload(index, job))});"
        )
      end

      def cancel_requested
        execute_or_queue('setCancelRequested();')
      end

      def finish(plan, errors, success_count, cancelled: false)
        @running = false
        STAGES.each do |key, _label|
          next if @stage_totals.fetch(key, 0).zero?

          status = if @stage_failed[key]
                     'failed'
                   elsif @stage_completed[key] >= @stage_totals.fetch(key, 0)
                     'complete'
                   elsif cancelled
                     'cancelled'
                   else
                     'complete'
                   end
          set_status(key, status)
        end
        payload = {
          status: cancelled ? 'cancelled' : (errors.empty? ? 'success' : 'error'),
          title: cancelled ? 'OBJ Export 취소됨' : (errors.empty? ? 'OBJ Export 완료' : '일부 OBJ Export 실패'),
          message: result_message(plan, success_count, errors, cancelled),
          actions: %w[close openFolder]
        }
        execute_or_queue("setRunning(false);")
        execute_or_queue("setResult(#{JSON.generate(payload)});")
      end

      def busy?
        @running
      end

      def visible?
        @dialog && @dialog.visible?
      rescue StandardError
        false
      end

      def bring_to_front
        @dialog.bring_to_front if visible?
      end

      def close
        return false if busy?

        @dialog.close if visible?
        @dialog = nil
        true
      end

      private

      def dialog
        @dialog ||= build_dialog
      end

      def build_dialog
        dlg = ::UI::HtmlDialog.new(
          dialog_title: 'OBJ Helper',
          preferences_key: 'ULOL.SeoulSpaceObjExporter.Progress',
          scrollable: true,
          resizable: false,
          width: WIDTH,
          height: HEIGHT,
          style: ::UI::HtmlDialog::STYLE_DIALOG
        )
        dlg.add_action_callback('domReady') { handle_dom_ready }
        dlg.add_action_callback('visualReady') { handle_visual_ready }
        dlg.add_action_callback('resizeDialog') do |_context, content_height, chrome_height|
          resize_to_content(content_height, chrome_height)
        end
        dlg.add_action_callback('closeDialog') { close }
        dlg.add_action_callback('openFolder') { @controller.open_export_folder }
        dlg.set_can_close do
          request_cancel if busy?
          true
        end
        dlg.set_on_closed do
          @controller.cancel_export if @running
          @dialog = nil
          @dom_ready = false
          @visual_ready = false
        end
        dlg
      end

      def request_cancel
        @controller.cancel_export
      end

      def reset_state(plan)
        @plan = plan
        @dom_ready = false
        @visual_ready = false
        @pending_scripts = []
        @statuses = {}
        @stage_totals = plan.jobs.group_by(&:stage).transform_values(&:length)
        @stage_completed = Hash.new(0)
        @stage_failed = Hash.new(false)
        @running = false
      end

      def resize_to_content(content_height, chrome_height)
        content = [content_height.to_i, 0].max
        chrome = chrome_height.to_i
        chrome = TITLE_BAR_FALLBACK unless chrome.positive?
        desired_height = [[content + chrome, MIN_HEIGHT].max, MAX_HEIGHT].min
        @dialog.set_size(WIDTH, desired_height) if @dialog
      end

      def handle_dom_ready
        @dom_ready = true
        @dialog.execute_script(init_script)
        @statuses.each { |step, status| @dialog.execute_script("setStatus(#{step.inspect}, #{status.inspect});") }
        @pending_scripts.each { |script| @dialog.execute_script(script) }
        @pending_scripts.clear
      end

      def handle_visual_ready
        return if @visual_ready

        @visual_ready = true
        @ready_callback&.call
      end

      def set_status(stage, status)
        @statuses[stage.to_s] = status
        execute_or_queue("setStatus(#{stage.to_s.inspect}, #{status.inspect});")
      end

      def settle_stage(stage)
        return unless @stage_completed[stage] >= @stage_totals.fetch(stage, 0)

        set_status(stage, @stage_failed[stage] ? 'failed' : 'complete')
      end

      def job_payload(index, job)
        {
          index: index,
          completed: index + 1,
          total: @plan.jobs.length,
          stage: job.stage.to_s,
          filename: job.filename
        }
      end

      def init_script
        payload = {
          stages: STAGES.map do |key, label|
            { key: key.to_s, label: label, count: @stage_totals.fetch(key, 0) }
          end,
          jobs: @plan.jobs.each_with_index.map { |job, index| job.to_h(index) },
          directory: @plan.directory
        }
        "init(#{JSON.generate(payload)});"
      end

      def execute_or_queue(script)
        return unless visible?

        if @dom_ready
          @dialog.execute_script(script)
        else
          @pending_scripts << script
        end
      end

      def result_message(plan, success_count, errors, cancelled)
        lines = ["#{success_count} / #{plan.jobs.length}개 파일을 내보냈습니다.", plan.directory]
        lines << '진행 중이던 호출 반환 후 남은 작업을 취소했습니다.' if cancelled
        unless errors.empty?
          lines << ''
          errors.first(8).each { |error| lines << "#{error[:filename]}: #{error[:message]}" }
          lines << "외 #{errors.length - 8}건" if errors.length > 8
        end
        lines.join("\n")
      end
    end
  end
end
