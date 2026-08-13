# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class ExcludedElements
    MATCH_TYPES = %w[exact contains starts_with ends_with].freeze
    DEFAULTS = [
      { value: 'POI', match_type: 'contains', enabled: true }.freeze
    ].freeze

    def initialize(rules = nil)
      source = rules.nil? ? DEFAULTS : rules
      seen = {}
      @rules = Array(source).filter_map do |rule|
        normalized_rule = normalize_rule(rule)
        next unless normalized_rule

        key = [normalized_rule[:match_type], self.class.normalize_name(normalized_rule[:value])]
        next if seen[key]

        seen[key] = true
        normalized_rule
      end
    end

    def match?(name)
      normalized_name = self.class.normalize_name(name)
      @rules.any? do |rule|
        next false unless rule[:enabled]

        pattern = self.class.normalize_name(rule[:value])
        case rule[:match_type]
        when 'contains' then normalized_name.include?(pattern)
        when 'starts_with' then normalized_name.start_with?(pattern)
        when 'ends_with' then normalized_name.end_with?(pattern)
        else normalized_name == pattern
        end
      end
    end

    def payload
      @rules.map(&:dup)
    end

    def self.normalize_name(name)
      name.to_s.strip.downcase.gsub(/[\s_\-]+/, '')
    end

    private

    def normalize_rule(rule)
      if rule.respond_to?(:each_pair)
        value = rule[:value] || rule['value'] || rule[:name] || rule['name']
        match_type = (rule[:match_type] || rule['match_type'] || 'exact').to_s
        enabled = rule[:enabled] == true || rule['enabled'] == true
      else
        value = rule
        match_type = 'exact'
        enabled = true
      end

      display_value = value.to_s.strip
      return nil if self.class.normalize_name(display_value).empty?

      match_type = 'exact' unless MATCH_TYPES.include?(match_type)
      { value: display_value, match_type: match_type, enabled: enabled }
    end
  end
end
