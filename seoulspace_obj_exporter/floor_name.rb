# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class FloorName
    attr_reader :kind, :number

    def self.parse(value)
      normalized = value.to_s.downcase.gsub(/[\s_\-]+/, '')
      normalized = normalized.sub(/rm\z/, '')

      case normalized
      when /\A0*(\d+)f\z/, /\Af0*(\d+)\z/
        new(:ground, Regexp.last_match(1).to_i)
      when /\A지상0*(\d+)층\z/
        new(:ground, Regexp.last_match(1).to_i)
      when /\A0*(\d+)b\z/, /\Ab0*(\d+)\z/
        new(:basement, Regexp.last_match(1).to_i)
      when /\A지하0*(\d+)층\z/
        new(:basement, Regexp.last_match(1).to_i)
      end
    end

    def initialize(kind, number)
      @kind = kind
      @number = number
    end

    def key
      "#{kind}:#{number}"
    end

    def output_prefix
      case kind
      when :ground then "#{number}F"
      when :basement then "B#{number}"
      when :lobby then 'LB'
      when :roof then 'RF'
      end
    end

    def section_label
      case kind
      when :ground then '지상'
      when :basement then '지하'
      when :lobby then '로비'
      when :roof then '옥상'
      end
    end

    def floor_label
      case kind
      when :lobby then '로비층'
      when :roof then "옥상층 (#{number}층)"
      else "#{number}층"
      end
    end

    def sort_key
      case kind
      when :basement then [0, number, 0]
      when :lobby then [1, 0, 0]
      when :ground then [2, number, 0]
      when :roof then [3, number, 0]
      end
    end

    def to_h
      {
        key: key,
        kind: kind.to_s,
        number: number,
        output_prefix: output_prefix,
        section_label: section_label,
        floor_label: floor_label
      }
    end
  end
end
