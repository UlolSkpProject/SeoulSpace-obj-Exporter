# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../seoulspace_obj_exporter/name_rules'
require_relative '../seoulspace_obj_exporter/group_aliases'
require_relative '../seoulspace_obj_exporter/excluded_elements'
require_relative '../seoulspace_obj_exporter/floor_name'
require_relative '../seoulspace_obj_exporter/floor_name_settings'
require_relative '../seoulspace_obj_exporter/model_scanner'

class ModelScannerTest < Minitest::Test
  FakeEntity = Struct.new(:name, :persistent_id, :transformation)

  class FakeQuery
    attr_reader :root

    def initialize(root)
      @root = root
    end

    def root_containers
      [root]
    end

    def container_children(*)
      []
    end

    def display_name(entity, fallback: '')
      entity.name.empty? ? fallback : entity.name
    end

    def visible?(*)
      true
    end

    def path_for(entities)
      entities.map(&:name).join('/')
    end

    def persistent_id(entity)
      entity.persistent_id
    end

    def natural_sort_key(value)
      value
    end
  end

  def test_scanner_only_classifies_and_builds_domain_candidates
    root = FakeEntity.new('BoundingBox', 7, Object.new)
    scanner = SeoulSpaceObjExporter::ModelScanner.new(Object.new, query: FakeQuery.new(root))

    result = scanner.scan

    assert_equal 1, result.candidates.length
    assert_equal :bounding_box, result.candidates[0].kind
    assert_equal 'bounding_box:7', result.candidates[0].id
    refute result.candidates[0].respond_to?(:to_h)
    refute result.candidates[0].respond_to?(:selected_for)
  end
end
