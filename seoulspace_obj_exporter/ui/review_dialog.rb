# frozen_string_literal: true
# encoding: UTF-8

require 'json'

module SeoulSpaceObjExporter
  module UI
    class ReviewDialog
      WIDTH = 880
      HEIGHT = 680

      def initialize(controller)
        @controller = controller
        @dialog = nil
        @scan_result = nil
        @dom_ready = false
      end

      def show(scan_result)
        @scan_result = scan_result
        @dom_ready = false
        dialog.set_file(File.join(__dir__, 'review', 'index.html'))
        dialog.show
        dialog.set_size(WIDTH, HEIGHT)
      end

      def refresh(scan_result)
        @scan_result = scan_result
        push_payload
      end

      def export_cancelled(message = nil)
        execute("exportCancelled(#{JSON.generate(message)});")
      end

      def show_error(message)
        execute("showError(#{JSON.generate(message.to_s)});")
      end

      def close
        @dialog.close if visible?
        @dialog = nil
        @dom_ready = false
      end

      def visible?
        @dialog && @dialog.visible?
      rescue StandardError
        false
      end

      private

      def dialog
        @dialog ||= build_dialog
      end

      def build_dialog
        dlg = ::UI::HtmlDialog.new(
          dialog_title: 'SeoulSpace_obj_Exporter',
          preferences_key: 'ULOL.SeoulSpaceObjExporter.Review',
          scrollable: true,
          resizable: true,
          width: WIDTH,
          height: HEIGHT,
          min_width: 720,
          min_height: 520,
          style: ::UI::HtmlDialog::STYLE_DIALOG
        )
        dlg.add_action_callback('domReady') do
          @dom_ready = true
          push_payload
        end
        dlg.add_action_callback('refreshScan') { @controller.refresh_review }
        dlg.add_action_callback('updateSettings') do |_context, options, aliases, floor_names, excluded_elements|
          @controller.update_settings(options, aliases, floor_names, excluded_elements)
        end
        dlg.add_action_callback('startExport') do |_context, selected_ids, options|
          @controller.start_export(Array(selected_ids), options)
        end
        dlg.add_action_callback('closeDialog') { close }
        dlg.set_on_closed do
          @dialog = nil
          @dom_ready = false
        end
        dlg
      end

      def push_payload
        return unless @dom_ready && @scan_result

        payload = @scan_result.payload.merge(@controller.settings_payload)
        execute("renderScan(#{JSON.generate(payload)});")
      end

      def execute(script)
        @dialog.execute_script(script) if visible?
      end
    end
  end
end
