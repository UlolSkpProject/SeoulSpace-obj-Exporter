# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class ExportOptions
    DEFAULTS = {
      units: 'm',
      triangulated_faces: false,
      doublesided_faces: false,
      edges: false,
      texture_maps: true,
      swap_yz: true
    }.freeze

    BOOLEAN_KEYS = %i[
      triangulated_faces
      doublesided_faces
      edges
      texture_maps
      swap_yz
    ].freeze

    UNIT_VALUES = %w[model inch foot yard mile mm cm m km].freeze

    def initialize(values = nil)
      source = normalized_hash(values)
      @values = DEFAULTS.merge(source)
      @values[:units] = DEFAULTS[:units] unless UNIT_VALUES.include?(@values[:units])
      BOOLEAN_KEYS.each { |key| @values[key] = @values[key] == true }
    end

    def payload
      @values.dup
    end

    def exporter_options
      @values.merge(
        selectionset_only: false,
        show_summary: false
      )
    end

    private

    def normalized_hash(values)
      return {} unless values.respond_to?(:each_pair)

      values.each_pair.each_with_object({}) do |(key, value), result|
        symbol_key = key.to_s.to_sym
        next unless DEFAULTS.key?(symbol_key)

        result[symbol_key] = symbol_key == :units ? value.to_s : value
      end
    end
  end
end
