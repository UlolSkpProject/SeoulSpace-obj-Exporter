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

  def test_special_floors_are_disabled_by_default_with_requested_name_choices
    settings = SeoulSpaceObjExporter::FloorNameSettings.new
    payload = settings.payload

    assert_nil settings.parse('LB', :modeling)
    assert_nil settings.parse('RF', :rm)
    assert_equal ['LB', '로비층'], payload[:modeling_lobby][:values]
    assert_equal ['RF', '옥상'], payload[:modeling_roof][:values]
    assert_equal ['LB RM', '로비층 RM'], payload[:rm_lobby][:values]
    assert_equal ['RF RM', '옥상 RM'], payload[:rm_roof][:values]
    assert_equal 'LB', payload[:modeling_lobby][:selected]
    assert_equal 'RF', payload[:modeling_roof][:selected]
    assert_equal 'LB RM', payload[:rm_lobby][:selected]
    assert_equal 'RF RM', payload[:rm_roof][:selected]
    assert_equal SeoulSpaceObjExporter::FloorNameSettings::SPECIAL_DEFAULTS, payload[:special]
  end

  def test_separate_lobby_preserves_regular_first_floor_number
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      special: { lobby_enabled: true, lobby_mode: 'separate' }
    )

    lobby = settings.parse('LB', :modeling)
    first = settings.parse('1F', :modeling)
    assert_floor lobby, :lobby, 0
    assert_floor first, :ground, 1
    assert_equal 'LB', lobby.output_prefix
    assert_equal '1F', first.output_prefix
    assert_equal [1, 0, 0], lobby.sort_key
    assert_equal [2, 1, 0], first.sort_key
    assert_nil settings.parse('로비층', :modeling)
  end

  def test_lobby_as_first_floor_merges_with_regular_first_floor
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      special: { lobby_enabled: true, lobby_mode: 'first' }
    )

    assert_floor settings.parse('LB', :modeling), :ground, 1
    assert_equal settings.parse('LB', :modeling).key, settings.parse('1F', :modeling).key
  end

  def test_roof_name_selection_and_actual_floor_number
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      rm_lobby: { values: ['LB', '로비층'], selected: '로비층' },
      rm_roof: { values: ['RF', '옥상'], selected: '옥상' },
      special: { lobby_enabled: true, roof_enabled: true, roof_floor: 8 }
    )

    assert_floor settings.parse('로비층', :rm), :lobby, 0
    assert_floor settings.parse('옥상', :rm), :roof, 8
    assert_nil settings.parse('LB', :rm)
    assert_nil settings.parse('RF', :rm)
    assert_equal 'RF', settings.parse('옥상', :rm).output_prefix
    assert_equal '옥상층 (8층)', settings.parse('옥상', :rm).floor_label
  end

  def test_special_floor_sort_order_is_basement_lobby_ground_roof
    floors = [
      SeoulSpaceObjExporter::FloorName.new(:roof, 0),
      SeoulSpaceObjExporter::FloorName.new(:ground, 1),
      SeoulSpaceObjExporter::FloorName.new(:lobby, 0),
      SeoulSpaceObjExporter::FloorName.new(:basement, 1)
    ]

    assert_equal %i[basement lobby ground roof], floors.sort_by(&:sort_key).map(&:kind)
  end

  def test_rm_uses_rm_suffix_for_special_floor_default_names
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      special: { lobby_enabled: true, roof_enabled: true, roof_floor: 0 }
    )

    assert_floor settings.parse('LB RM', :rm), :lobby, 0
    assert_floor settings.parse('RF RM', :rm), :roof, 0
    assert_nil settings.parse('LB', :rm)
    assert_nil settings.parse('RF', :rm)
    assert_floor settings.parse('LB', :modeling), :lobby, 0
    assert_floor settings.parse('RF', :modeling), :roof, 0
    assert_equal 0, settings.payload[:special][:roof_floor]
  end

  def test_special_floor_names_can_be_custom_and_roof_number_is_clamped
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      modeling_lobby: { values: ['Main Lobby'], selected: 'Main Lobby' },
      modeling_roof: { values: ['Upper Terrace'], selected: 'Upper Terrace' },
      special: { lobby_enabled: true, roof_enabled: true, roof_floor: 999 }
    )

    assert_floor settings.parse('Main Lobby', :modeling), :lobby, 0
    assert_floor settings.parse('Upper Terrace', :modeling), :roof, 100

    negative_floor = SeoulSpaceObjExporter::FloorNameSettings.new(
      special: { roof_enabled: true, roof_floor: -1 }
    )
    assert_equal 0, negative_floor.payload[:special][:roof_floor]
  end

  private

  def assert_floor(floor, kind, number)
    refute_nil floor
    assert_equal kind, floor.kind
    assert_equal number, floor.number
  end
end
