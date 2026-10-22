# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/export_options'
require_relative '../seoulspace_obj_exporter/name_rules'
require_relative '../seoulspace_obj_exporter/floor_name'
require_relative '../seoulspace_obj_exporter/floor_name_settings'
require_relative '../seoulspace_obj_exporter/excluded_elements'
require_relative '../seoulspace_obj_exporter/extension_settings'

class ExtensionSettingsTest < Minitest::Test
  class MemoryStorage
    attr_reader :values

    def initialize
      @values = {}
    end

    def read_default(section, key, default)
      values.fetch([section, key], default)
    end

    def write_default(section, key, value)
      values[[section, key]] = value
      true
    end
  end

  class FailingStorage < MemoryStorage
    def write_default(*)
      false
    end
  end

  def test_round_trip_keeps_export_floor_and_exclusion_settings
    storage = MemoryStorage.new
    settings = SeoulSpaceObjExporter::ExtensionSettings.new(
      export_options: { units: 'cm', swap_yz: false },
      floor_names: {
        modeling_ground: ['LEVEL 01'],
        modeling_basement: ['LOWER 01'],
        rm_ground: ['ROOM LEVEL 01'],
        rm_basement: ['ROOM LOWER 01']
      },
      excluded_elements: ['Temporary', 'Guide']
    )

    settings.save(storage)
    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)
    persisted = JSON.parse(storage.values.fetch([self.class.settings_section, self.class.settings_key]))

    assert_equal 'cm', loaded.export_options.payload[:units]
    refute loaded.export_options.payload[:swap_yz]
    assert_equal ['LEVEL 01'], loaded.floor_names.payload[:modeling_ground][:values]
    assert_equal 'LEVEL 01', loaded.floor_names.payload[:modeling_ground][:selected]
    assert_equal ['ROOM LOWER 01'], loaded.floor_names.payload[:rm_basement][:values]
    assert_equal %w[Temporary Guide], loaded.excluded_elements.payload.map { |rule| rule[:value] }
    assert_equal 5, persisted['settings_version']
    refute persisted.dig('name_rules').key?('groups')
  end

  def test_invalid_saved_json_uses_defaults
    storage = MemoryStorage.new
    storage.write_default(
      SeoulSpaceObjExporter::ExtensionSettings::SECTION,
      SeoulSpaceObjExporter::ExtensionSettings::KEY,
      '{broken'
    )

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal SeoulSpaceObjExporter::ExportOptions::DEFAULTS, loaded.export_options.payload
    assert_equal SeoulSpaceObjExporter::FloorNameSettings.new.payload, loaded.floor_names.payload
    assert_equal SeoulSpaceObjExporter::ExcludedElements::DEFAULTS, loaded.excluded_elements.payload
  end

  def test_exclusion_rule_modes_and_enabled_states_survive_round_trip
    storage = MemoryStorage.new
    rules = [
      { value: 'POI', match_type: 'contains', enabled: true },
      { value: '소방', match_type: 'starts_with', enabled: false }
    ]

    SeoulSpaceObjExporter::ExtensionSettings.new(excluded_elements: rules).save(storage)
    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal rules, loaded.excluded_elements.payload
  end

  def test_selected_floor_formats_survive_round_trip
    storage = MemoryStorage.new
    formats = {
      modeling_ground: { values: ['1F', 'F01'], selected: 'F01' },
      modeling_basement: { values: ['B1', 'B01'], selected: 'B01' },
      rm_ground: { values: ['1F', '1F RM'], selected: '1F RM' },
      rm_basement: { values: ['B1', 'B1 RM'], selected: 'B1 RM' }
    }

    SeoulSpaceObjExporter::ExtensionSettings.new(floor_names: formats).save(storage)
    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    formats.each do |key, setting|
      assert_equal setting, loaded.floor_names.payload.fetch(key)
    end
    assert_equal SeoulSpaceObjExporter::FloorNameSettings::SPECIAL_DEFAULTS, loaded.floor_names.payload[:special]
  end

  def test_special_floor_settings_survive_round_trip
    storage = MemoryStorage.new
    input = {
      modeling_lobby: { values: ['LB', '로비층'], selected: '로비층' },
      rm_roof: { values: ['RF', '옥상'], selected: '옥상' },
      special: { lobby_enabled: true, lobby_mode: 'separate', roof_enabled: true, roof_floor: 12 }
    }

    SeoulSpaceObjExporter::ExtensionSettings.new(floor_names: input).save(storage)
    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal input[:special], loaded.floor_names.payload[:special]
    assert_equal '로비층', loaded.floor_names.payload[:modeling_lobby][:selected]
    assert_equal '옥상', loaded.floor_names.payload[:rm_roof][:selected]
  end

  def test_version_four_upgrade_discards_group_aliases_but_preserves_other_settings
    storage = MemoryStorage.new
    previous = {
      settings_version: 4,
      export_options: { units: 'cm', swap_yz: false, texture_maps: true },
      name_rules: {
        groups: {
          bounding_box: [{ value: 'Boundary', match_type: 'contains', enabled: true }],
          modeling: [{ value: 'MD', match_type: 'exact', enabled: false }],
          rm: [{ value: 'Rooms', match_type: 'starts_with', enabled: true }]
        },
        exclusions: [{ value: 'POI', match_type: 'contains', enabled: true }]
      },
      floor_formats: {
        modeling_ground: { values: ['1F', 'F01'], selected: 'F01' },
        modeling_basement: { values: ['B1'], selected: 'B1' },
        rm_ground: { values: ['1F RM'], selected: '1F RM' },
        rm_basement: { values: ['B1 RM'], selected: 'B1 RM' }
      }
    }
    storage.write_default(self.class.settings_section, self.class.settings_key, JSON.generate(previous))

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)
    persisted = JSON.parse(storage.values.fetch([self.class.settings_section, self.class.settings_key]))

    assert_equal 'cm', loaded.export_options.payload[:units]
    refute loaded.export_options.payload[:swap_yz]
    previous[:floor_formats].each do |key, setting|
      assert_equal setting, loaded.floor_names.payload.fetch(key)
    end
    assert_equal SeoulSpaceObjExporter::FloorNameSettings::SPECIAL_DEFAULTS, loaded.floor_names.payload[:special]
    assert_equal previous.dig(:name_rules, :exclusions), loaded.excluded_elements.payload
    assert_equal 5, persisted['settings_version']
    refute persisted.dig('name_rules').key?('groups')
    assert_equal previous.dig(:name_rules, :exclusions).map { |rule| rule.transform_keys(&:to_s) },
                 persisted.dig('name_rules', 'exclusions')
  end

  def test_older_floor_and_exclusion_values_survive_upgrade
    storage = MemoryStorage.new
    previous = {
      settings_version: 3,
      export_options: { units: 'km', texture_maps: false },
      group_aliases: { bounding_box: ['Bounds'], modeling: ['Building'], rm: ['Zones'] },
      floor_names: {
        modeling_ground: ['LEVEL 01'], modeling_basement: ['LOWER 01'],
        rm_ground: ['ROOM 01'], rm_basement: ['ROOM LOWER 01']
      },
      excluded_elements: [{ value: 'Custom', match_type: 'ends_with', enabled: true }]
    }
    storage.write_default(self.class.settings_section, self.class.settings_key, JSON.generate(previous))

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal 'km', loaded.export_options.payload[:units]
    refute loaded.export_options.payload[:texture_maps]
    assert_equal 'LEVEL 01', loaded.floor_names.payload[:modeling_ground][:selected]
    assert_equal previous[:excluded_elements], loaded.excluded_elements.payload
    persisted = JSON.parse(storage.values.fetch([self.class.settings_section, self.class.settings_key]))
    assert_equal 5, persisted['settings_version']
    refute persisted.dig('name_rules').key?('groups')
  end

  def test_previous_empty_exclusion_settings_use_current_default
    storage = MemoryStorage.new
    storage.write_default(
      self.class.settings_section,
      self.class.settings_key,
      JSON.generate('excluded_elements' => [])
    )

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal SeoulSpaceObjExporter::ExcludedElements::DEFAULTS, loaded.excluded_elements.payload
  end

  def test_failed_upgrade_keeps_converted_settings_in_memory_with_warning
    storage = FailingStorage.new
    storage.values[[self.class.settings_section, self.class.settings_key]] = JSON.generate(
      settings_version: 4,
      export_options: { units: 'mm' },
      floor_formats: { modeling_ground: ['LEVEL 01'] },
      name_rules: {
        groups: { modeling: [{ value: 'Modeling', match_type: 'exact', enabled: true }] },
        exclusions: [{ value: 'POI', match_type: 'contains', enabled: true }]
      }
    )

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal 'mm', loaded.export_options.payload[:units]
    assert_equal 'LEVEL 01', loaded.floor_names.payload[:modeling_ground][:selected]
    assert_match(/최신 형식/, loaded.settings_warning)
  end

  def self.settings_section
    SeoulSpaceObjExporter::ExtensionSettings::SECTION
  end

  def self.settings_key
    SeoulSpaceObjExporter::ExtensionSettings::KEY
  end
end
