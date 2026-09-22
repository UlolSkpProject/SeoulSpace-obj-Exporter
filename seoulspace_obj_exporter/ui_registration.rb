# frozen_string_literal: true
# encoding: UTF-8

require_relative 'seoul_space_toolbar'

unless defined?(SeoulSpacePluginsMenu)
  module SeoulSpacePluginsMenu
    EXPECTED_GROUPS = %i[tag rm verify indoorgml obj manager].freeze
    FALLBACK_DELAY = 0.25
    @groups = {}
    @timer_id = nil
    @built = false

    class << self
      def korean?
        return false unless defined?(::Sketchup) && ::Sketchup.respond_to?(:get_locale)
        ::Sketchup.get_locale.to_s.downcase.start_with?('ko')
      end

      def text(english, korean)
        korean? ? korean : english
      end

      def add_group
        target_menu = menu
        target_menu.add_separator if @group_registered
        result = yield(target_menu)
        @group_registered = true
        result
      end

      def register(group, order:, &builder)
        raise ArgumentError, 'menu builder is required' unless builder
        @groups[group.to_sym] = { order: Integer(order), builder: builder }

        if ready?
          cancel_timer
          build
        else
          schedule_build
        end
      end

      private

      def menu
        @menu ||= ::UI.menu('Extensions').add_submenu(
          text('SeoulSpace Plugins', 'SeoulSpace 플러그인')
        )
      end

      def ready?
        (EXPECTED_GROUPS - @groups.keys).empty?
      end

      def schedule_build
        return if @built
        return unless ::UI.respond_to?(:start_timer)
        cancel_timer
        @timer_id = ::UI.start_timer(FALLBACK_DELAY, false) do
          @timer_id = nil
          build
        end
      end

      def cancel_timer
        return unless @timer_id
        ::UI.stop_timer(@timer_id)
        @timer_id = nil
      rescue StandardError
        @timer_id = nil
      end

      def build
        return if @built || @groups.empty?
        target_menu = menu
        @groups.values.sort_by { |group| group[:order] }.each_with_index do |group, index|
          target_menu.add_separator if index.positive?
          group[:builder].call(target_menu)
        end
        @built = true
      rescue StandardError => e
        puts "[SeoulSpacePluginsMenu] Build failed: #{e.class}: #{e.message}"
      end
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
      description = SeoulSpacePluginsMenu.text(
        'Export OBJ files according to the defined rules.',
        '정해진 규칙에 따라 OBJ 형식으로 내보냅니다.'
      )
      command.tooltip = SeoulSpacePluginsMenu.text('OBJ Export', 'OBJ 내보내기')
      command.status_bar_text = description
      icon_path = File.join(ROOT_PATH, 'icons', 'export_obj.svg')
      if File.exist?(icon_path)
        command.small_icon = icon_path
        command.large_icon = icon_path
      end
      SeoulSpacePluginsMenu.register(:obj, order: 50) { |menu| menu.add_item(command) }
      SeoulSpaceToolbar.register(:obj, order: 50, items: [command])
      @registered = true
    end
  end
end
