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
      kind == :ground ? "#{number}F" : "B#{number}"
    end

    def section_label
      kind == :ground ? '지상' : '지하'
    end

    def floor_label
      "#{number}층"
    end

    def sort_key
      [kind == :ground ? 0 : 1, number]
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
