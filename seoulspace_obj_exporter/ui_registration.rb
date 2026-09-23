# frozen_string_literal: true
# encoding: UTF-8

require_relative 'seoul_space_toolbar'

module SeoulSpacePluginsMenu
  desired_groups = %i[tag rm verify indoorgml obj manager].freeze
  if const_defined?(:EXPECTED_GROUPS, false) && const_get(:EXPECTED_GROUPS) != desired_groups
    remove_const(:EXPECTED_GROUPS)
  end
  const_set(:EXPECTED_GROUPS, desired_groups) unless const_defined?(:EXPECTED_GROUPS, false)
  const_set(:FALLBACK_DELAY, 0.25) unless const_defined?(:FALLBACK_DELAY, false)

  @groups ||= {}
  @timer_id = nil unless instance_variable_defined?(:@timer_id)
  @built = false unless instance_variable_defined?(:@built)
  @built_groups ||= if @built
                      @groups.keys.each_with_object({}) { |key, memo| memo[key] = true }
                    else
                      {}
                    end
  @group_registered = false unless instance_variable_defined?(:@group_registered)

  class << self
    def korean?
      return false unless defined?(::Sketchup) && ::Sketchup.respond_to?(:get_locale)

      ::Sketchup.get_locale.to_s.downcase.start_with?('ko')
    end

    def text(english, korean)
      korean? ? korean : english
    end

    # Compatibility for older extensions that still add a group directly.
    def add_group
      target_menu = menu
      target_menu.add_separator if @group_registered
      result = yield(target_menu)
      @group_registered = true
      result
    end

    def register(group, order:, &builder)
      raise ArgumentError, 'menu builder is required' unless builder

      key = group.to_sym
      @groups[key] = {
        order: Integer(order),
        builder: builder
      }

      if @built
        append_group(key)
      elsif ready?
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
      @built_groups = {}

      @groups.sort_by { |_key, group| group[:order] }.each_with_index do |(key, group), index|
        target_menu.add_separator if index.positive?
        group[:builder].call(target_menu)
        @built_groups[key] = true
      end

      @built = true
    rescue StandardError => e
      puts "[SeoulSpacePluginsMenu] Build failed: #{e.class}: #{e.message}"
    end

    def append_group(key)
      return if @built_groups[key]

      group = @groups[key]
      return unless group

      target_menu = menu
      target_menu.add_separator unless @built_groups.empty?
      group[:builder].call(target_menu)
      @built_groups[key] = true
    rescue StandardError => e
      puts "[SeoulSpacePluginsMenu] Late group append failed (#{key}): #{e.class}: #{e.message}"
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
