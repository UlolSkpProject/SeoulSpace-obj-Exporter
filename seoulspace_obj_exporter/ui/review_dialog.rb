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
        @payload = nil
        @dom_ready = false
      end

      def show(payload)
        @payload = payload
        @dom_ready = false
        dialog.set_file(File.join(__dir__, 'review', 'index.html'))
        dialog.show
        dialog.set_size(WIDTH, HEIGHT)
      end

      def render_review(payload)
        @payload = payload
        execute("renderReview(#{JSON.generate(payload)});")
      end

      def apply_selection_resolution(payload)
        execute("applySelectionResolution(#{JSON.generate(payload)});")
      end

      def show_root_group_options(payload)
        execute("receiveRootGroupOptions(#{JSON.generate(payload)});")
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
          dialog_title: 'OBJ Helper',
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
        dlg.add_action_callback('rootGroupOptions') do |_context, role|
          @controller.root_group_options(role)
        end
        dlg.add_action_callback('selectRootGroup') do |_context, role, entity_id|
          @controller.select_root_group(role, entity_id)
        end
        dlg.add_action_callback('updateSettings') do |_context, section, values|
          @controller.update_settings(section, values)
        end
        dlg.add_action_callback('resolveSelection') do |_context, scan_token, revision, checked_ids|
          @controller.resolve_selection(scan_token, revision, Array(checked_ids))
        end
        dlg.add_action_callback('startExport') do |_context, scan_token, checked_ids|
          @controller.start_export(scan_token, Array(checked_ids))
        end
        dlg.add_action_callback('closeDialog') { close }
        dlg.set_on_closed do
          @dialog = nil
          @dom_ready = false
        end
        dlg
      end

      def push_payload
        return unless @dom_ready && @payload

        execute("renderReview(#{JSON.generate(@payload)});")
      end

      def execute(script)
        @dialog.execute_script(script) if visible?
      end
    end
  end
end
