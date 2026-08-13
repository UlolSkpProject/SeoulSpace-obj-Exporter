# frozen_string_literal: true

require 'minitest/autorun'

$LOADED_FEATURES << 'sketchup.rb' unless $LOADED_FEATURES.include?('sketchup.rb')

module Sketchup
  class Group; end
  class ComponentInstance; end

  module_function

  def active_model
    nil
  end

  def read_default(_section, _key, default)
    default
  end

  def write_default(*)
    true
  end
end

module UI
  class FakeMenu
    def add_item(*)
      true
    end
  end

  class Command
    attr_accessor :tooltip, :status_bar_text, :small_icon, :large_icon

    def initialize(*)
      true
    end
  end

  class Toolbar
    def initialize(*)
      true
    end

    def add_item(*)
      true
    end

    def restore
      true
    end
  end

  module_function

  def menu(*)
    FakeMenu.new
  end
end

require_relative '../seoulspace_obj_exporter/core'

class CoreBootTest < Minitest::Test
  def test_core_bootstraps_controller_and_ui_registration
    assert_instance_of SeoulSpaceObjExporter::ApplicationController, SeoulSpaceObjExporter::APPLICATION
    assert_instance_of SeoulSpaceObjExporter::UiRegistration, SeoulSpaceObjExporter::UI_REGISTRATION
  end
end
