# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class GroupAliases
    KEYS = %i[bounding_box modeling rm].freeze
    DEFAULTS = {
      bounding_box: %w[BB BoundingBox].freeze,
      modeling: %w[Modeling 모델링 MD].freeze,
      rm: %w[RM].freeze
    }.freeze

    def initialize(values = nil)
      source = values.respond_to?(:each_pair) ? values : {}
      @values = KEYS.each_with_object({}) do |key, result|
        aliases = source[key] || source[key.to_s]
        normalized = normalize_aliases(aliases)
        result[key] = normalized.empty? ? DEFAULTS.fetch(key).dup : normalized
      end
    end

    def match?(key, name)
      normalized_name = self.class.normalize_name(name)
      @values.fetch(key).any? { |alias_name| self.class.normalize_name(alias_name) == normalized_name }
    end

    def payload
      @values.transform_values(&:dup)
    end

    def self.normalize_name(name)
      name.to_s.strip.downcase.gsub(/[\s_\-]+/, '')
    end

    private

    def normalize_aliases(aliases)
      seen = {}
      Array(aliases).filter_map do |alias_name|
        display_name = alias_name.to_s.strip
        normalized_name = self.class.normalize_name(display_name)
        next if normalized_name.empty? || seen[normalized_name]

        seen[normalized_name] = true
        display_name
      end
    end
  end
end
