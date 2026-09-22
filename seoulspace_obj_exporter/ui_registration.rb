# frozen_string_literal: true
# encoding: UTF-8

unless defined?(SeoulSpacePluginsMenu)
  module SeoulSpacePluginsMenu
    def self.korean?
      return false unless defined?(::Sketchup) && ::Sketchup.respond_to?(:get_locale)

      ::Sketchup.get_locale.to_s.downcase.start_with?('ko')
    end

    def self.text(english, korean)
      korean? ? korean : english
    end

    def self.menu
      @menu ||= ::UI.menu('Extensions').add_submenu(
        text('SeoulSpace Plugins', '서울시 공간구축사업 Plugins')
      )
    end

    def self.add_group
      target_menu = menu
      target_menu.add_separator if @group_registered
      result = yield(target_menu)
      @group_registered = true
      result
    end
  end
end

module SeoulSpaceObjExporter
  class UiRegistration
    def initialize(controller)
      @controller = controller
    end

    def register
      return if @registered

      command = ::UI::Command.new(
        SeoulSpacePluginsMenu.text('OBJ Export', 'OBJ 내보내기')
      ) { @controller.show_dialog }
      command.tooltip = 'SeoulSpace OBJ Exporter'
      command.status_bar_text = 'Bounding Box, Modeling, RM 구역을 OBJ로 일괄 내보냅니다.'
      icon_path = File.join(ROOT_PATH, 'icons', 'export_obj.svg')
      if File.exist?(icon_path)
        command.small_icon = icon_path
        command.large_icon = icon_path
      end
      SeoulSpacePluginsMenu.add_group { |menu| menu.add_item(command) }
      toolbar = ::UI::Toolbar.new('SeoulSpace OBJ Exporter')
      toolbar.add_item(command)
      toolbar.restore
      @registered = true
    end
  end
end
