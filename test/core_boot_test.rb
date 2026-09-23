# frozen_string_literal: true

require 'minitest/autorun'

$LOADED_FEATURES << 'sketchup.rb' unless $LOADED_FEATURES.include?('sketchup.rb')

module Sketchup
  class Group; end
  class ComponentInstance; end

  @locale = 'ko'

  module_function

  def active_model
    nil
  end

  def get_locale
    @locale
  end

  def set_locale(locale)
    @locale = locale
  end

  def read_default(_section, _key, default)
    default
  end

  def write_default(*)
    true
  end
end

module UI
  class << self
    attr_accessor :submenu_names, :command_names, :separator_count
  end

  self.submenu_names = []
  self.command_names = []
  self.separator_count = 0

  class FakeMenu
    def add_submenu(name)
      UI.submenu_names << name
      self
    end

    def add_item(*)
      true
    end

    def add_separator
      UI.separator_count += 1
    end
  end

  class Command
    attr_accessor :tooltip, :status_bar_text, :small_icon, :large_icon

    def initialize(name, *)
      UI.command_names << name
    end
  end

  class Toolbar
    def initialize(*)
      @length = 0
    end

    def add_item(*)
      @length += 1
      true
    end

    def add_separator
      @length += 1
      true
    end

    attr_reader :length

    def get_last_state
      0
    end

    def restore
      true
    end

    def show
      true
    end

    def visible?
      true
    end
  end

  module_function

  def menu(*)
    FakeMenu.new
  end

  def start_timer(*)
    yield
    1
  end

  def stop_timer(*)
    true
  end
end

require_relative '../seoulspace_obj_exporter/core'

class CoreBootTest < Minitest::Test
  def test_core_bootstraps_controller_and_ui_registration
    assert_instance_of SeoulSpaceObjExporter::ApplicationController, SeoulSpaceObjExporter::APPLICATION
    assert_instance_of SeoulSpaceObjExporter::UiRegistration, SeoulSpaceObjExporter::UI_REGISTRATION
    assert_includes UI.submenu_names, 'SeoulSpace 플러그인'
    assert_includes UI.command_names, 'OBJ 내보내기'
  end

  def test_uses_english_labels_outside_korean_locale
    Sketchup.set_locale('en-US')

    assert_equal 'SeoulSpace Plugins', SeoulSpacePluginsMenu.text(
      'SeoulSpace Plugins',
      'SeoulSpace 플러그인'
    )
  ensure
    Sketchup.set_locale('ko')
  end
  def test_adds_one_separator_before_each_additional_extension_group
    SeoulSpacePluginsMenu.instance_variable_set(:@group_registered, nil)
    UI.separator_count = 0

    SeoulSpacePluginsMenu.add_group { |menu| menu.add_item('First extension') }
    assert_equal 0, UI.separator_count

    SeoulSpacePluginsMenu.add_group { |menu| menu.add_item('Second extension') }

    assert_equal 1, UI.separator_count
  end
end
