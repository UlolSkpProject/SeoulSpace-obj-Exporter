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
    def jobs
      []
    end

    def empty?
      false
    end

    def directory
      '.'
    end
  end

  FakeDefinition = Struct.new(:entities)
  FakeTarget = Struct.new(:entity, :instance_path)

  class ExportModel
    attr_reader :calls

    def initialize(result = true)
      @result = result
      @calls = []
    end

    def export(path, options)
      calls << [path, options]
      @result
    end
  end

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
    session = SeoulSpaceObjExporter::ModelContextSession.new(model)

    session.start

    assert_nil model.active_path
    assert_equal original_path, session.instance_variable_get(:@active_path)
  end

  def test_each_job_can_reassert_model_root
    model = FakeModel.new([Object.new], FakeSelection.new([]))
    session = SeoulSpaceObjExporter::ModelContextSession.new(model)

    session.ensure_root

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
    job = Struct.new(:targets).new([FakeTarget.new(root, [root])])
    plan = SeoulSpaceObjExporter::VisibilityPlanner.new(
      model: model,
      jobs: [job],
      excluded_elements: SeoulSpaceObjExporter::ExcludedElements.new(%w[Temporary Guide])
    ).build.fetch(0)
    session = SeoulSpaceObjExporter::VisibilitySession.new(model)

    session.apply(plan)

    refute root.hidden?
    refute included.hidden?
    assert direct_excluded.hidden?
    assert deep_excluded.hidden?
    assert other_root.hidden?
    refute face.hidden?

    session.restore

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
    job = Struct.new(:targets).new([FakeTarget.new(chosen, [root, chosen])])
    plan = SeoulSpaceObjExporter::VisibilityPlanner.new(
      model: model, jobs: [job], excluded_elements: SeoulSpaceObjExporter::ExcludedElements.new([])
    ).build.fetch(0)
    session = SeoulSpaceObjExporter::VisibilitySession.new(model)
    session.apply(plan)

    refute root.hidden?
    refute chosen.hidden?
    assert sibling.hidden?

    session.restore
    refute sibling.hidden?
  end

  def test_visibility_changes_are_diffed_between_jobs_and_restored_once_at_end
    floor_one = FakeEntity.new('1F')
    floor_two = FakeEntity.new('2F')
    modeling = FakeEntity.new('Modeling', [floor_one, floor_two])
    bounding_box = FakeEntity.new('BB')
    model = FakeModel.new(nil, FakeSelection.new([]), [bounding_box, modeling])
    job_type = Struct.new(:targets)
    jobs = [
      job_type.new([FakeTarget.new(bounding_box, [bounding_box])]),
      job_type.new([FakeTarget.new(floor_one, [modeling, floor_one])])
    ]
    plans = SeoulSpaceObjExporter::VisibilityPlanner.new(
      model: model, jobs: jobs, excluded_elements: SeoulSpaceObjExporter::ExcludedElements.new([])
    ).build
    session = SeoulSpaceObjExporter::VisibilitySession.new(model)

    session.apply(plans.fetch(0))
    refute bounding_box.hidden?
    assert modeling.hidden?

    session.apply(plans.fetch(1))
    assert bounding_box.hidden?
    refute modeling.hidden?
    refute floor_one.hidden?
    assert floor_two.hidden?

    session.restore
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

  def test_obj_export_adapter_validates_targets_and_calls_model_export
    entity = FakeEntity.new('Target')
    model = ExportModel.new
    adapter = SeoulSpaceObjExporter::ObjExportAdapter.new(model, { texture_maps: true })
    job = Struct.new(:targets, :filename) do
      def path(directory)
        File.join(directory, filename)
      end
    end.new([FakeTarget.new(entity, [entity])], '1F.obj')

    assert adapter.export(job, 'output')
    assert_equal File.join('output', '1F.obj'), model.calls[0][0]
    assert_equal true, model.calls[0][1][:texture_maps]
  end
end
