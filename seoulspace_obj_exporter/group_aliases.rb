# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class GroupAliases
    KEYS = %i[bounding_box modeling rm].freeze
    MATCH_TYPES = %w[exact contains starts_with ends_with].freeze
    DEFAULTS = {
      bounding_box: [
        { value: 'BB', match_type: 'exact', enabled: true }.freeze,
        { value: 'BoundingBox', match_type: 'exact', enabled: true }.freeze
      ].freeze,
      modeling: [
        { value: 'Modeling', match_type: 'exact', enabled: true }.freeze,
        { value: '모델링', match_type: 'exact', enabled: true }.freeze,
        { value: 'MD', match_type: 'exact', enabled: true }.freeze
      ].freeze,
      rm: [
        { value: 'RM', match_type: 'exact', enabled: true }.freeze
      ].freeze
    }.freeze

    def initialize(values = nil)
      source = values.respond_to?(:each_pair) ? values : {}
      @values = KEYS.each_with_object({}) do |key, result|
        rules = source.key?(key) ? source[key] : source[key.to_s]
        rules = DEFAULTS.fetch(key) if rules.nil?
        result[key] = normalize_rules(rules)
      end
    end

    def match?(key, name)
      normalized_name = self.class.normalize_name(name)
      @values.fetch(key).any? do |rule|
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
      @values.transform_values { |rules| rules.map(&:dup) }
    end

    def self.normalize_name(name)
      name.to_s.strip.downcase.gsub(/[\s_\-]+/, '')
    end

    private

    def normalize_rules(rules)
      seen = {}
      Array(rules).filter_map do |rule|
        normalized_rule = normalize_rule(rule)
        next unless normalized_rule

        display_name = normalized_rule[:value]
        normalized_name = self.class.normalize_name(display_name)
        key = [normalized_rule[:match_type], normalized_name]
        next if seen[key]

        seen[key] = true
        normalized_rule
      end
    end

    def normalize_rule(rule)
      if rule.respond_to?(:each_pair)
        value = rule[:value] || rule['value'] || rule[:name] || rule['name']
        match_type = (rule[:match_type] || rule['match_type'] || 'exact').to_s
        enabled_present = rule.key?(:enabled) || rule.key?('enabled')
        enabled = enabled_present ? (rule[:enabled] == true || rule['enabled'] == true) : true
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
