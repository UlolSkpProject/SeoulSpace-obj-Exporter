# frozen_string_literal: true
# encoding: UTF-8

require 'json'

module SeoulSpaceObjExporter
  class ExtensionSettings
    SECTION = 'ULOL.SeoulSpaceObjExporter'.freeze
    KEY = 'settings'.freeze
    SETTINGS_VERSION = 5
    PREVIOUS_EXCLUDED_DEFAULTS = [
      ['POI', 'exact', false],
      ['소방 POI', 'exact', false]
    ].freeze

    attr_reader :export_options, :floor_names, :excluded_elements, :settings_warning

    def self.defaults_payload
      {
        default_export_options: ExportOptions.new.payload,
        default_floor_names: FloorNameSettings.new.payload,
        default_excluded_elements: ExcludedElements.new.payload,
        name_rule_match_types: NameRuleSet.schema
      }
    end

    def self.load(storage = Sketchup)
      raw = storage.read_default(SECTION, KEY, nil)
      parsed = raw.is_a?(String) && !raw.empty? ? JSON.parse(raw) : {}
      version = parsed.fetch('settings_version', 1).to_i
      settings = version >= SETTINGS_VERSION ? from_current(parsed) : from_previous(parsed, version)
      upgrade_storage(settings, storage) if version < SETTINGS_VERSION
      settings
    rescue JSON::ParserError, TypeError
      new
    end

    def self.from_current(parsed)
      name_rules = parsed['name_rules'].respond_to?(:each_pair) ? parsed['name_rules'] : {}
      new(
        export_options: parsed['export_options'],
        floor_names: parsed['floor_formats'],
        excluded_elements: name_rules.key?('exclusions') ? name_rules['exclusions'] : nil
      )
    end

    def self.from_previous(parsed, version)
      name_rules = parsed['name_rules'].respond_to?(:each_pair) ? parsed['name_rules'] : {}
      excluded_elements = if version >= 4
                            name_rules.key?('exclusions') ? name_rules['exclusions'] : nil
                          else
                            parsed['excluded_elements']
                          end
      if (version < 2 && Array(excluded_elements).empty?) ||
         (version < 3 && previous_excluded_defaults?(excluded_elements))
        excluded_elements = nil
      end
      new(
        export_options: parsed['export_options'],
        floor_names: parsed['floor_formats'] || parsed['floor_names'],
        excluded_elements: excluded_elements
      )
    end

    def self.upgrade_storage(settings, storage)
      settings.save(storage)
    rescue StandardError => error
      settings.send(:settings_warning=, "기존 설정을 최신 형식으로 저장하지 못했습니다: #{error.message}")
    end

    def self.previous_excluded_defaults?(rules)
      normalized = Array(rules).map do |rule|
        next unless rule.respond_to?(:each_pair)

        [
          (rule['value'] || rule[:value]).to_s.strip,
          (rule['match_type'] || rule[:match_type] || 'exact').to_s,
          rule['enabled'] == true || rule[:enabled] == true
        ]
      end
      normalized == PREVIOUS_EXCLUDED_DEFAULTS
    end

    def initialize(export_options: nil, floor_names: nil, excluded_elements: nil)
      @export_options = ExportOptions.new(export_options)
      @floor_names = FloorNameSettings.new(floor_names)
      @excluded_elements = ExcludedElements.new(excluded_elements)
      @settings_warning = nil
    end

    def payload
      {
        settings_version: SETTINGS_VERSION,
        export_options: export_options.payload,
        name_rules: {
          exclusions: excluded_elements.payload
        },
        floor_formats: floor_names.payload
      }
    end

    def review_payload
      {
        export_options: export_options.payload,
        floor_names: floor_names.payload,
        excluded_elements: excluded_elements.payload
      }
    end

    def save(storage = Sketchup)
      saved = storage.write_default(SECTION, KEY, JSON.generate(payload))
      raise 'SketchUp 전역 설정 저장소에 기록하지 못했습니다.' unless saved

      self
    end

    private

    attr_writer :settings_warning
  end
end
