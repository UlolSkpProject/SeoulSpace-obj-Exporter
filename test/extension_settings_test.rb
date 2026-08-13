# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/export_options'
require_relative '../seoulspace_obj_exporter/group_aliases'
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

  def test_round_trip_through_sketchup_style_global_storage
    storage = MemoryStorage.new
    settings = SeoulSpaceObjExporter::ExtensionSettings.new(
      export_options: { units: 'cm', swap_yz: false },
      group_aliases: {
        bounding_box: ['Boundary'],
        modeling: ['Structure'],
        rm: ['Rooms']
      },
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

    assert_equal 'cm', loaded.export_options.payload[:units]
    refute loaded.export_options.payload[:swap_yz]
    assert_equal ['Boundary'], loaded.group_aliases.payload[:bounding_box].map { |rule| rule[:value] }
    assert_equal ['Structure'], loaded.group_aliases.payload[:modeling].map { |rule| rule[:value] }
    assert_equal ['Rooms'], loaded.group_aliases.payload[:rm].map { |rule| rule[:value] }
    assert loaded.group_aliases.payload.values.flatten.all? { |rule| rule[:enabled] }
    assert loaded.group_aliases.payload.values.flatten.all? { |rule| rule[:match_type] == 'exact' }
    assert_equal ['LEVEL 01'], loaded.floor_names.payload[:modeling_ground][:values]
    assert_equal 'LEVEL 01', loaded.floor_names.payload[:modeling_ground][:selected]
    assert_equal ['ROOM LOWER 01'], loaded.floor_names.payload[:rm_basement][:values]
    assert_equal %w[Temporary Guide], loaded.excluded_elements.payload.map { |rule| rule[:value] }
    assert loaded.excluded_elements.payload.all? { |rule| rule[:enabled] }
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
    assert_equal SeoulSpaceObjExporter::GroupAliases::DEFAULTS, loaded.group_aliases.payload
    assert_equal SeoulSpaceObjExporter::FloorNameSettings::DEFAULTS, loaded.floor_names.payload
    assert_equal SeoulSpaceObjExporter::ExcludedElements::DEFAULTS, loaded.excluded_elements.payload
  end

  def test_old_empty_exclusion_settings_migrate_to_current_default
    storage = MemoryStorage.new
    storage.write_default(
      SeoulSpaceObjExporter::ExtensionSettings::SECTION,
      SeoulSpaceObjExporter::ExtensionSettings::KEY,
      JSON.generate('excluded_elements' => [])
    )

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal SeoulSpaceObjExporter::ExcludedElements::DEFAULTS, loaded.excluded_elements.payload
    assert loaded.excluded_elements.match?('소방 POI')
  end

  def test_version_two_automatic_presets_migrate_to_current_default
    storage = MemoryStorage.new
    legacy_rules = [
      { value: 'POI', match_type: 'exact', enabled: false },
      { value: '소방 POI', match_type: 'exact', enabled: false }
    ]
    storage.write_default(
      SeoulSpaceObjExporter::ExtensionSettings::SECTION,
      SeoulSpaceObjExporter::ExtensionSettings::KEY,
      JSON.generate(settings_version: 2, excluded_elements: legacy_rules)
    )

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal SeoulSpaceObjExporter::ExcludedElements::DEFAULTS, loaded.excluded_elements.payload
  end

  def test_version_two_empty_custom_rules_remain_empty
    storage = MemoryStorage.new
    storage.write_default(
      SeoulSpaceObjExporter::ExtensionSettings::SECTION,
      SeoulSpaceObjExporter::ExtensionSettings::KEY,
      JSON.generate(settings_version: 2, excluded_elements: [])
    )

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_empty loaded.excluded_elements.payload
  end

  def test_exclusion_rule_modes_and_enabled_states_survive_global_storage_round_trip
    storage = MemoryStorage.new
    rules = [
      { value: 'POI', match_type: 'contains', enabled: true },
      { value: '소방', match_type: 'starts_with', enabled: false }
    ]

    SeoulSpaceObjExporter::ExtensionSettings.new(excluded_elements: rules).save(storage)
    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal rules, loaded.excluded_elements.payload
  end

  def test_group_name_rule_modes_and_enabled_states_survive_global_storage_round_trip
    storage = MemoryStorage.new
    rules = {
      bounding_box: [{ value: 'Boundary', match_type: 'contains', enabled: true }],
      modeling: [{ value: 'Model', match_type: 'starts_with', enabled: false }],
      rm: [{ value: 'Rooms', match_type: 'ends_with', enabled: true }]
    }

    SeoulSpaceObjExporter::ExtensionSettings.new(group_aliases: rules).save(storage)
    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal rules, loaded.group_aliases.payload
  end

  def test_selected_floor_formats_survive_global_storage_round_trip
    storage = MemoryStorage.new
    formats = {
      modeling_ground: { values: ['1F', 'F01'], selected: 'F01' },
      modeling_basement: { values: ['1B', 'B01'], selected: 'B01' },
      rm_ground: { values: ['1F', '1F RM'], selected: '1F RM' },
      rm_basement: { values: ['1B', 'B1 RM'], selected: 'B1 RM' }
    }

    SeoulSpaceObjExporter::ExtensionSettings.new(floor_names: formats).save(storage)
    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal formats, loaded.floor_names.payload
  end

  def test_version_three_settings_migrate_losslessly_to_version_four
    storage = MemoryStorage.new
    legacy = {
      settings_version: 3,
      export_options: { units: 'cm', swap_yz: false, texture_maps: true },
      group_aliases: {
        bounding_box: [{ value: 'Boundary', match_type: 'contains', enabled: true }],
        modeling: [{ value: 'MD', match_type: 'exact', enabled: false }],
        rm: [{ value: 'Rooms', match_type: 'starts_with', enabled: true }]
      },
      floor_names: {
        modeling_ground: { values: ['1F', 'F01'], selected: 'F01' },
        modeling_basement: { values: ['B1'], selected: 'B1' },
        rm_ground: { values: ['1F RM'], selected: '1F RM' },
        rm_basement: { values: ['B1 RM'], selected: 'B1 RM' }
      },
      excluded_elements: [{ value: 'POI', match_type: 'contains', enabled: true }]
    }
    storage.write_default(self.class.settings_section, self.class.settings_key, JSON.generate(legacy))

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)
    persisted = JSON.parse(storage.values.fetch([self.class.settings_section, self.class.settings_key]))

    assert_equal 4, persisted['settings_version']
    assert_equal 'cm', loaded.export_options.payload[:units]
    refute loaded.export_options.payload[:swap_yz]
    assert_equal legacy[:group_aliases], loaded.group_aliases.payload
    assert_equal legacy[:floor_names], loaded.floor_names.payload
    assert_equal legacy[:excluded_elements], loaded.excluded_elements.payload
    assert_equal JSON.parse(JSON.generate(legacy[:group_aliases])), persisted.dig('name_rules', 'groups')
    assert_equal legacy[:excluded_elements].map { |rule| rule.transform_keys(&:to_s) }, persisted.dig('name_rules', 'exclusions')
  end

  def test_version_one_and_two_custom_values_survive_v4_migration
    [1, 2].each do |version|
      storage = MemoryStorage.new
      legacy = {
        settings_version: version,
        export_options: { units: 'km', texture_maps: false },
        group_aliases: { bounding_box: ['Bounds'], modeling: ['Building'], rm: ['Zones'] },
        floor_names: {
          modeling_ground: ['LEVEL 01'], modeling_basement: ['LOWER 01'],
          rm_ground: ['ROOM 01'], rm_basement: ['ROOM LOWER 01']
        },
        excluded_elements: [{ value: 'Custom', match_type: 'ends_with', enabled: true }]
      }
      storage.write_default(self.class.settings_section, self.class.settings_key, JSON.generate(legacy))

      loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

      assert_equal 'km', loaded.export_options.payload[:units]
      refute loaded.export_options.payload[:texture_maps]
      assert_equal 'Bounds', loaded.group_aliases.payload[:bounding_box][0][:value]
      assert_equal 'LEVEL 01', loaded.floor_names.payload[:modeling_ground][:selected]
      assert_equal legacy[:excluded_elements], loaded.excluded_elements.payload
      persisted = storage.values.fetch([self.class.settings_section, self.class.settings_key])
      assert_equal 4, JSON.parse(persisted)['settings_version']
    end
  end

  def test_failed_v4_migration_keeps_converted_settings_in_memory_with_warning
    storage = FailingStorage.new
    storage.values[[self.class.settings_section, self.class.settings_key]] = JSON.generate(
      settings_version: 3,
      export_options: { units: 'mm' },
      group_aliases: { bounding_box: ['Boundary'], modeling: ['Structure'], rm: ['Rooms'] }
    )

    loaded = SeoulSpaceObjExporter::ExtensionSettings.load(storage)

    assert_equal 'mm', loaded.export_options.payload[:units]
    assert_equal 'Boundary', loaded.group_aliases.payload[:bounding_box][0][:value]
    assert_match(/v4/, loaded.migration_warning)
  end

  def self.settings_section
    SeoulSpaceObjExporter::ExtensionSettings::SECTION
  end

  def self.settings_key
    SeoulSpaceObjExporter::ExtensionSettings::KEY
  end
end
