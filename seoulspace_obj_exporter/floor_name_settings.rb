# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class FloorNameSettings
    KEYS = %i[modeling_ground modeling_basement rm_ground rm_basement].freeze
    DEFAULTS = {
      modeling_ground: ['1F', '01F', 'F01', '지상 1층'].freeze,
      modeling_basement: ['1B', '01B', 'B01', '지하 1층'].freeze,
      rm_ground: ['1F', '01F', 'F01', '지상 1층', '1F RM', '01F RM', 'F01 RM', '지상 1층 RM'].freeze,
      rm_basement: ['1B', '01B', 'B01', '지하 1층', '1B RM', '01B RM', 'B01 RM', '지하 1층 RM'].freeze
    }.freeze

    def initialize(values = nil)
      source = values.respond_to?(:each_pair) ? values : {}
      @values = KEYS.each_with_object({}) do |key, result|
        names = source[key] || source[key.to_s]
        normalized = normalize_names(names)
        result[key] = normalized.empty? ? DEFAULTS.fetch(key).dup : normalized
      end
    end

    def parse(value, scope)
      normalized_value = normalize_name(value)
      keys_for(scope).each do |key|
        @values.fetch(key).each do |sample|
          number = match_number(normalized_value, sample)
          next unless number&.positive?

          kind = key.to_s.end_with?('_ground') ? :ground : :basement
          return FloorName.new(kind, number)
        end
      end
      nil
    end

    def payload
      @values.transform_values(&:dup)
    end

    private

    def keys_for(scope)
      prefix = scope.to_sym == :rm ? 'rm' : 'modeling'
      ["#{prefix}_ground".to_sym, "#{prefix}_basement".to_sym]
    end

    def normalize_names(names)
      seen = {}
      Array(names).filter_map do |name|
        display_name = name.to_s.strip
        normalized = normalize_name(display_name)
        next if normalized.empty? || !normalized.match?(/\d+/) || seen[normalized]

        seen[normalized] = true
        display_name
      end
    end

    def normalize_name(value)
      value.to_s.strip.downcase.gsub(/[\s_\-]+/, '')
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
