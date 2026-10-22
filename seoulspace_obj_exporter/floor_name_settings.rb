# frozen_string_literal: true
# encoding: UTF-8

require_relative 'name_rules'

module SeoulSpaceObjExporter
  class FloorNameSettings
    KEYS = %i[
      modeling_ground modeling_basement rm_ground rm_basement
      modeling_lobby modeling_roof rm_lobby rm_roof
    ].freeze
    SPECIAL_DEFAULTS = {
      lobby_enabled: false,
      lobby_mode: 'separate',
      roof_enabled: false,
      roof_floor: 1
    }.freeze
    DEFAULTS = {
      modeling_ground: {
        values: ['1F', '01F', 'F01', '지상 1층'].freeze,
        selected: '1F'
      }.freeze,
      modeling_basement: {
        values: ['B1', '01B', 'B01', '지하 1층'].freeze,
        selected: 'B1'
      }.freeze,
      rm_ground: {
        values: ['1F', '01F', 'F01', '지상 1층', '1F RM', '01F RM', 'F01 RM', '지상 1층 RM'].freeze,
        selected: '1F'
      }.freeze,
      rm_basement: {
        values: ['B1', '01B', 'B01', '지하 1층', 'B1 RM', '01B RM', 'B01 RM', '지하 1층 RM'].freeze,
        selected: 'B1'
      }.freeze,
      modeling_lobby: { values: ['LB', '로비층'].freeze, selected: 'LB' }.freeze,
      modeling_roof: { values: ['RF', '옥상'].freeze, selected: 'RF' }.freeze,
      rm_lobby: { values: ['LB RM', '로비층 RM'].freeze, selected: 'LB RM' }.freeze,
      rm_roof: { values: ['RF RM', '옥상 RM'].freeze, selected: 'RF RM' }.freeze
    }.freeze

    def initialize(values = nil)
      source = values.respond_to?(:each_pair) ? values : {}
      @values = KEYS.each_with_object({}) do |key, result|
        raw_setting = source.key?(key) ? source[key] : source[key.to_s]
        result[key] = normalize_setting(raw_setting, DEFAULTS.fetch(key), special: special_key?(key))
      end
      @special = normalize_special(source[:special] || source['special'])
    end

    def parse(value, scope)
      normalized_value = normalize_name(value)
      keys_for(scope).each do |key|
        sample = @values.fetch(key).fetch(:selected)
        if key.to_s.end_with?('_lobby')
          next unless @special[:lobby_enabled] && normalized_value == normalize_name(sample)

          return @special[:lobby_mode] == 'first' ? FloorName.new(:ground, 1) : FloorName.new(:lobby, 0)
        end
        if key.to_s.end_with?('_roof')
          next unless @special[:roof_enabled] && normalized_value == normalize_name(sample)

          return FloorName.new(:roof, @special[:roof_floor])
        end

        number = match_number(normalized_value, sample)
        next unless number&.positive?

        kind = key.to_s.end_with?('_ground') ? :ground : :basement
        return FloorName.new(kind, number)
      end
      nil
    end

    def payload
      @values.transform_values do |setting|
        { values: setting[:values].dup, selected: setting[:selected].dup }
      end.merge(special: @special.dup)
    end

    private

    def keys_for(scope)
      prefix = scope.to_sym == :rm ? 'rm' : 'modeling'
      ["#{prefix}_ground".to_sym, "#{prefix}_basement".to_sym,
       "#{prefix}_lobby".to_sym, "#{prefix}_roof".to_sym]
    end

    def special_key?(key)
      key.to_s.end_with?('_lobby', '_roof')
    end

    def normalize_special(raw)
      source = raw.respond_to?(:each_pair) ? raw : {}
      value = ->(key) { source.key?(key) ? source[key] : source[key.to_s] }
      mode = value.call(:lobby_mode).to_s
      floor = begin
        Integer(value.call(:roof_floor))
      rescue ArgumentError, TypeError
        SPECIAL_DEFAULTS[:roof_floor]
      end
      {
        lobby_enabled: value.call(:lobby_enabled) == true,
        lobby_mode: %w[first separate].include?(mode) ? mode : SPECIAL_DEFAULTS[:lobby_mode],
        roof_enabled: value.call(:roof_enabled) == true,
        roof_floor: floor.clamp(0, 100)
      }
    end

    def normalize_names(names, special: false)
      seen = {}
      Array(names).filter_map do |name|
        display_name = name.to_s.strip
        normalized = normalize_name(display_name)
        next if normalized.empty? || (!special && !normalized.match?(/\d+/)) || seen[normalized]

        seen[normalized] = true
        display_name
      end
    end

    def normalize_setting(raw_setting, default_setting, special: false)
      if raw_setting.respond_to?(:each_pair)
        names = raw_setting[:values] || raw_setting['values'] || raw_setting[:formats] || raw_setting['formats']
        selected = raw_setting[:selected] || raw_setting['selected']
      else
        names = raw_setting
        selected = nil
      end

      normalized_names = normalize_names(names, special: special)
      normalized_names = default_setting.fetch(:values).dup if normalized_names.empty?
      selected_name = find_name(normalized_names, selected) || normalized_names.first
      { values: normalized_names, selected: selected_name }
    end

    def find_name(names, selected)
      normalized_selected = normalize_name(selected)
      return nil if normalized_selected.empty?

      names.find { |name| normalize_name(name) == normalized_selected }
    end

    def normalize_name(value)
      NameNormalizer.call(value)
    end

    def match_number(normalized_value, sample)
      normalized_sample = normalize_name(sample)
      digit_match = normalized_sample.match(/\d+/)
      return nil unless digit_match

      prefix = normalized_sample[0...digit_match.begin(0)]
      suffix = normalized_sample[digit_match.end(0)..]
      match = normalized_value.match(/\A#{Regexp.escape(prefix)}0*(\d+)#{Regexp.escape(suffix)}\z/)
      match && match[1].to_i
    end
  end
end
