# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class UiRegistration
    def initialize(controller)
      @controller = controller
    end

    def register
      return if @registered

      command = ::UI::Command.new('OBJ Helper') { @controller.show_dialog }
      command.tooltip = 'OBJ Helper'
      command.status_bar_text = 'Bounding Box, 구조물, RM 구역을 OBJ로 일괄 내보냅니다.'
      icon_path = File.join(ROOT_PATH, 'icons', 'export_obj.svg')
      if File.exist?(icon_path)
        command.small_icon = icon_path
        command.large_icon = icon_path
      end
      ::UI.menu('Extensions').add_item(command)
      toolbar = ::UI::Toolbar.new('OBJ Helper')
      toolbar.add_item(command)
      toolbar.restore
      @registered = true
    end
  end
end
