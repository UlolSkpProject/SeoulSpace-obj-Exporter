# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/floor_name'
require_relative '../seoulspace_obj_exporter/floor_name_settings'

class FloorNameSettingsTest < Minitest::Test
  def test_default_modeling_formats_extract_any_floor_number
    settings = SeoulSpaceObjExporter::FloorNameSettings.new

    assert_floor settings.parse('F02', :modeling), :ground, 2
    assert_floor settings.parse('B12', :modeling), :basement, 12
    assert_floor settings.parse('지상 7층', :modeling), :ground, 7
  end

  def test_default_rm_formats_include_rm_suffix
    settings = SeoulSpaceObjExporter::FloorNameSettings.new

    assert_floor settings.parse('01F RM', :rm), :ground, 1
    assert_floor settings.parse('B03_RM', :rm), :basement, 3
  end

  def test_custom_examples_define_number_position_and_scope
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      modeling_ground: ['LEVEL 01'],
      modeling_basement: ['LOWER 01'],
      rm_ground: ['ROOM LEVEL 01'],
      rm_basement: ['ROOM LOWER 01']
    )

    assert_floor settings.parse('LEVEL 08', :modeling), :ground, 8
    assert_floor settings.parse('ROOM LOWER 04', :rm), :basement, 4
    assert_nil settings.parse('ROOM LEVEL 08', :modeling)
  end

  def test_names_without_digits_are_ignored_and_empty_categories_use_defaults
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(modeling_ground: ['Ground'])

    assert_floor settings.parse('F03', :modeling), :ground, 3
  end

  private

  def assert_floor(floor, kind, number)
    refute_nil floor
    assert_equal kind, floor.kind
    assert_equal number, floor.number
  end
end
