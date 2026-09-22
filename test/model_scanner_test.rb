# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../seoulspace_obj_exporter/name_rules'
require_relative '../seoulspace_obj_exporter/excluded_elements'
require_relative '../seoulspace_obj_exporter/floor_name'
require_relative '../seoulspace_obj_exporter/floor_name_settings'
require_relative '../seoulspace_obj_exporter/model_scanner'

class ModelScannerTest < Minitest::Test
  FakeEntity = Struct.new(:name, :persistent_id, :transformation)

  class FakeQuery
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

  def test_scanner_uses_explicitly_selected_bounding_box_root
    root = FakeEntity.new('Anything', 7, Object.new)
    scanner = SeoulSpaceObjExporter::ModelScanner.new(
      Object.new,
      roots: { bounding_box: root },
      query: FakeQuery.new
    )

    result = scanner.scan

    assert_equal 1, result.candidates.length
    assert_equal :bounding_box, result.candidates[0].kind
    assert_equal 'bounding_box:7', result.candidates[0].id
    refute result.candidates[0].respond_to?(:to_h)
    refute result.candidates[0].respond_to?(:selected_for)
  end

  def test_scanner_does_not_infer_root_role_from_group_name
    named_like_modeling = FakeEntity.new('Modeling', 8, Object.new)
    scanner = SeoulSpaceObjExporter::ModelScanner.new(
      Object.new,
      roots: {},
      query: FakeQuery.new
    )

    result = scanner.scan

    assert_empty result.candidates
    refute_includes result.candidates.map(&:entity), named_like_modeling
  end
end
