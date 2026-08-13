# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/floor_name'
require_relative '../seoulspace_obj_exporter/floor_name_settings'

class FloorNameSettingsTest < Minitest::Test
  def test_default_modeling_uses_selected_ground_and_basement_formats
    settings = SeoulSpaceObjExporter::FloorNameSettings.new

    assert_floor settings.parse('02F', :modeling), :ground, 2
    assert_floor settings.parse('B12', :modeling), :basement, 12
    assert_nil settings.parse('12B', :modeling)
    assert_nil settings.parse('지상 7층', :modeling)
  end

  def test_default_rm_uses_only_the_selected_first_format
    settings = SeoulSpaceObjExporter::FloorNameSettings.new

    assert_floor settings.parse('07F', :rm), :ground, 7
    assert_floor settings.parse('B03', :rm), :basement, 3
    assert_nil settings.parse('01F RM', :rm)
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

  def test_only_selected_format_is_used_while_all_values_remain_in_payload
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      modeling_ground: {
        values: ['1F', 'F01', '지상 1층'],
        selected: 'F01'
      }
    )

    assert_floor settings.parse('F08', :modeling), :ground, 8
    assert_nil settings.parse('8F', :modeling)
    assert_equal ['1F', 'F01', '지상 1층'], settings.payload[:modeling_ground][:values]
    assert_equal 'F01', settings.payload[:modeling_ground][:selected]
  end

  def test_legacy_array_selects_its_first_format
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(modeling_ground: ['F01', '1F'])

    assert_floor settings.parse('F09', :modeling), :ground, 9
    assert_nil settings.parse('9F', :modeling)
  end

  def test_names_without_digits_are_ignored_and_empty_categories_use_defaults
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(modeling_ground: ['Ground'])

    assert_floor settings.parse('03F', :modeling), :ground, 3
  end

  def test_default_basement_formats_use_b_prefix
    payload = SeoulSpaceObjExporter::FloorNameSettings.new.payload

    assert_equal 'B1', payload[:modeling_basement][:selected]
    assert_equal 'B1', payload[:rm_basement][:selected]
    assert_includes payload[:rm_basement][:values], 'B1 RM'
    refute_includes payload[:rm_basement][:values], '1B RM'
  end

  private

  def assert_floor(floor, kind, number)
    refute_nil floor
    assert_equal kind, floor.kind
    assert_equal number, floor.number
  end
end
