# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  module NameNormalizer
    module_function

    def call(value)
      value.to_s.strip.downcase.gsub(/[\s_\-]+/, '')
    end
  end

  class NameRule
    MATCH_TYPES = %w[exact contains starts_with ends_with].freeze
    MATCH_LABELS = {
      'exact' => '완전 일치',
      'contains' => '포함',
      'starts_with' => '로 시작',
      'ends_with' => '로 끝'
    }.freeze

    attr_reader :value, :match_type

    def self.from(raw, missing_enabled: true)
      if raw.respond_to?(:each_pair)
        value = raw[:value] || raw['value'] || raw[:name] || raw['name']
        match_type = (raw[:match_type] || raw['match_type'] || 'exact').to_s
        enabled_present = raw.key?(:enabled) || raw.key?('enabled')
        enabled = enabled_present ? (raw[:enabled] == true || raw['enabled'] == true) : missing_enabled
      else
        value = raw
        match_type = 'exact'
        enabled = true
      end

      display_value = value.to_s.strip
      return nil if NameNormalizer.call(display_value).empty?

      match_type = 'exact' unless MATCH_TYPES.include?(match_type)
      new(display_value, match_type, enabled)
    end

    def initialize(value, match_type, enabled)
      @value = value
      @match_type = match_type
      @enabled = enabled == true
    end

    def enabled?
      @enabled
    end

    def match?(name)
      return false unless enabled?

      normalized_name = NameNormalizer.call(name)
      pattern = NameNormalizer.call(value)
      case match_type
      when 'contains' then normalized_name.include?(pattern)
      when 'starts_with' then normalized_name.start_with?(pattern)
      when 'ends_with' then normalized_name.end_with?(pattern)
      else normalized_name == pattern
      end
    end

    def dedupe_key
      [match_type, NameNormalizer.call(value)]
    end

    def to_h
      { value: value.dup, match_type: match_type.dup, enabled: enabled? }
    end
  end

  class NameRuleSet
    attr_reader :rules

    def initialize(values = nil, defaults: [], missing_enabled: true)
      source = values.nil? ? defaults : values
      seen = {}
      @rules = Array(source).filter_map do |raw|
        rule = NameRule.from(raw, missing_enabled: missing_enabled)
        next unless rule
        next if seen[rule.dedupe_key]

        seen[rule.dedupe_key] = true
        rule
      end.freeze
    end

    def match?(name)
      rules.any? { |rule| rule.match?(name) }
    end

    def payload
      rules.map(&:to_h)
    end

    def self.schema
      NameRule::MATCH_TYPES.map do |value|
        { value: value, label: NameRule::MATCH_LABELS.fetch(value) }
      end
    end
  end
end
