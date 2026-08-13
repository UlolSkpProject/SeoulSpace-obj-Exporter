# frozen_string_literal: true
# encoding: UTF-8

require_relative 'name_rules'

module SeoulSpaceObjExporter
  class ExcludedElements
    MATCH_TYPES = NameRule::MATCH_TYPES
    DEFAULTS = [
      { value: 'POI', match_type: 'contains', enabled: true }.freeze
    ].freeze

    def initialize(rules = nil)
      @rule_set = NameRuleSet.new(rules, defaults: DEFAULTS, missing_enabled: false)
    end

    def match?(name)
      @rule_set.match?(name)
    end

    def payload
      @rule_set.payload
    end

    def self.normalize_name(name)
      NameNormalizer.call(name)
    end
  end
end
