# frozen_string_literal: true
# encoding: UTF-8

require 'json'

module SeoulSpaceObjExporter
  class ExtensionSettings
    SECTION = 'ULOL.SeoulSpaceObjExporter'.freeze
    KEY = 'settings'.freeze
    SETTINGS_VERSION = 3
    LEGACY_EXCLUDED_DEFAULTS = [
      ['POI', 'exact', false],
      ['소방 POI', 'exact', false]
    ].freeze

    attr_reader :export_options, :group_aliases, :floor_names, :excluded_elements

    def self.defaults_payload
      {
        default_export_options: ExportOptions.new.payload,
        default_group_aliases: GroupAliases.new.payload,
        default_floor_names: FloorNameSettings.new.payload,
        default_excluded_elements: ExcludedElements.new.payload
      }
    end

    def self.load(storage = Sketchup)
      raw = storage.read_default(SECTION, KEY, nil)
      parsed = raw.is_a?(String) && !raw.empty? ? JSON.parse(raw) : {}
      excluded_elements = parsed['excluded_elements']
      settings_version = parsed.fetch('settings_version', 1).to_i
      if (settings_version < 2 && Array(excluded_elements).empty?) ||
         (settings_version < SETTINGS_VERSION && legacy_excluded_defaults?(excluded_elements))
        excluded_elements = nil
      end
      new(
        export_options: parsed['export_options'],
        group_aliases: parsed['group_aliases'],
        floor_names: parsed['floor_names'],
        excluded_elements: excluded_elements
      )
    rescue JSON::ParserError, TypeError
      new
    end

    def self.legacy_excluded_defaults?(rules)
      normalized = Array(rules).map do |rule|
        next unless rule.respond_to?(:each_pair)

        [
          (rule['value'] || rule[:value]).to_s.strip,
          (rule['match_type'] || rule[:match_type] || 'exact').to_s,
          rule['enabled'] == true || rule[:enabled] == true
        ]
      end
      normalized == LEGACY_EXCLUDED_DEFAULTS
    end

    def initialize(export_options: nil, group_aliases: nil, floor_names: nil, excluded_elements: nil)
      @export_options = ExportOptions.new(export_options)
      @group_aliases = GroupAliases.new(group_aliases)
      @floor_names = FloorNameSettings.new(floor_names)
      @excluded_elements = ExcludedElements.new(excluded_elements)
    end

    def payload
      {
        settings_version: SETTINGS_VERSION,
        export_options: export_options.payload,
        group_aliases: group_aliases.payload,
        floor_names: floor_names.payload,
        excluded_elements: excluded_elements.payload
      }
    end

    def save(storage = Sketchup)
      saved = storage.write_default(SECTION, KEY, JSON.generate(payload))
      raise 'SketchUp 전역 설정 저장소에 기록하지 못했습니다.' unless saved

      self
    end
  end
end
