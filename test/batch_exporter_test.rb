# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/export_options'
require_relative '../seoulspace_obj_exporter/excluded_elements'
require_relative '../seoulspace_obj_exporter/batch_exporter'

class BatchExporterTest < Minitest::Test
  FakeSelection = Struct.new(:items) do
    def to_a
      items.dup
    end
  end

  FakeModel = Struct.new(:active_path, :selection, :entities)
  class FakePlan
    def empty?
      false
    end
  end

  FakeDefinition = Struct.new(:entities)
  FakeTarget = Struct.new(:entity, :instance_path)

  class FakeEntity
    attr_accessor :hidden
    attr_reader :name, :definition

    def initialize(name, children = [])
      @name = name
      @definition = FakeDefinition.new(children)
      @hidden = false
    end

    def hidden?
      hidden
    end
  end

  class FakeDrawingElement
    attr_accessor :hidden

    def initialize
      @hidden = false
    end

    def hidden?
      hidden
    end
  end

  def test_preserving_context_moves_active_path_to_model_root
    original_path = [Object.new]
    model = FakeModel.new(original_path, FakeSelection.new([]))
    exporter = SeoulSpaceObjExporter::BatchExporter.new(
      model: model,
      plan: FakePlan.new,
      progress: Object.new
    )

    exporter.send(:preserve_model_context)

    assert_nil model.active_path
    assert_equal original_path, exporter.instance_variable_get(:@original_active_path)
  end

  def test_each_job_can_reassert_model_root
    model = FakeModel.new([Object.new], FakeSelection.new([]))
    exporter = SeoulSpaceObjExporter::BatchExporter.new(
      model: model,
      plan: FakePlan.new,
      progress: Object.new
    )

    exporter.send(:ensure_root_context)

    assert_nil model.active_path
  end

  def test_visibility_isolated_export_reveals_targets_and_keeps_named_exclusions_hidden
    face = FakeDrawingElement.new
    deep_excluded = FakeEntity.new('Guide')
    included = FakeEntity.new('Furniture', [face, deep_excluded])
    direct_excluded = FakeEntity.new('Temporary')
    root = FakeEntity.new('Root', [included, direct_excluded])
    other_root = FakeEntity.new('Other Root')
    model = FakeModel.new(nil, FakeSelection.new([]), [root, other_root])
    exporter = SeoulSpaceObjExporter::BatchExporter.new(
      model: model,
      plan: FakePlan.new,
      progress: Object.new,
      excluded_elements: SeoulSpaceObjExporter::ExcludedElements.new(%w[Temporary Guide])
    )

    exporter.send(:apply_job_visibility, [FakeTarget.new(root, [root])])

    refute root.hidden?
    refute included.hidden?
    assert direct_excluded.hidden?
    assert deep_excluded.hidden?
    assert other_root.hidden?
    refute face.hidden?

    exporter.send(:restore_visibility)

    refute root.hidden?
    refute included.hidden?
    refute direct_excluded.hidden?
    refute deep_excluded.hidden?
    refute other_root.hidden?
  end

  def test_partial_target_hides_its_siblings_without_walking_the_whole_subtree
    chosen = FakeEntity.new('Chosen')
    sibling = FakeEntity.new('Sibling')
    root = FakeEntity.new('Root', [chosen, sibling])
    model = FakeModel.new(nil, FakeSelection.new([]), [root])
    exporter = SeoulSpaceObjExporter::BatchExporter.new(
      model: model,
      plan: FakePlan.new,
      progress: Object.new
    )
    exporter.send(:apply_job_visibility, [FakeTarget.new(chosen, [root, chosen])])

    refute root.hidden?
    refute chosen.hidden?
    assert sibling.hidden?

    exporter.send(:restore_visibility)
    refute sibling.hidden?
  end

  def test_visibility_changes_are_diffed_between_jobs_and_restored_once_at_end
    floor_one = FakeEntity.new('1F')
    floor_two = FakeEntity.new('2F')
    modeling = FakeEntity.new('Modeling', [floor_one, floor_two])
    bounding_box = FakeEntity.new('BB')
    model = FakeModel.new(nil, FakeSelection.new([]), [bounding_box, modeling])
    exporter = SeoulSpaceObjExporter::BatchExporter.new(
      model: model,
      plan: FakePlan.new,
      progress: Object.new
    )

    exporter.send(:apply_job_visibility, [FakeTarget.new(bounding_box, [bounding_box])])
    refute bounding_box.hidden?
    assert modeling.hidden?

    exporter.send(:apply_job_visibility, [FakeTarget.new(floor_one, [modeling, floor_one])])
    assert bounding_box.hidden?
    refute modeling.hidden?
    refute floor_one.hidden?
    assert floor_two.hidden?

    exporter.send(:restore_visibility)
    refute bounding_box.hidden?
    refute modeling.hidden?
    refute floor_one.hidden?
    refute floor_two.hidden?
  end

  def test_cancel_marks_busy_batch_and_is_idempotent
    model = FakeModel.new(nil, FakeSelection.new([]), [])
    exporter = SeoulSpaceObjExporter::BatchExporter.new(
      model: model,
      plan: FakePlan.new,
      progress: Object.new
    )
    exporter.instance_variable_set(:@busy, true)

    assert exporter.cancel
    assert exporter.cancel_requested?
    assert exporter.cancel
  end
end
