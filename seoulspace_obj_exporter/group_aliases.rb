# frozen_string_literal: true
# encoding: UTF-8

require_relative 'name_rules'

module SeoulSpaceObjExporter
  class GroupAliases
    KEYS = %i[bounding_box modeling rm].freeze
    MATCH_TYPES = NameRule::MATCH_TYPES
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
      @rule_sets = KEYS.each_with_object({}) do |key, result|
        rules = source.key?(key) ? source[key] : source[key.to_s]
        result[key] = NameRuleSet.new(rules, defaults: DEFAULTS.fetch(key), missing_enabled: true)
      end
    end

    def match?(key, name)
      @rule_sets.fetch(key).match?(name)
    end

    def payload
      @rule_sets.transform_values(&:payload)
    end

    def self.normalize_name(name)
      NameNormalizer.call(name)
    end
  end
end
