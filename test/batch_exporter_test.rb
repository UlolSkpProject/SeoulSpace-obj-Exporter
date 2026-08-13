# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/export_options'
require_relative '../seoulspace_obj_exporter/excluded_elements'
require_relative '../seoulspace_obj_exporter/batch_exporter'

class BatchExporterTest < Minitest::Test
  class FakeSelection
    def initialize(items = [])
      @items = items.dup
    end

    def to_a
      @items.dup
    end

    def clear
      @items.clear
    end

    def add(items)
      @items.concat(Array(items)).uniq!
      self
    end
  end

  FakeDefinition = Struct.new(:entities, :name, :persistent_id)

  class FakeEntity
    attr_accessor :hidden
    attr_reader :name, :definition

    def initialize(name, children = [], definition_id: nil)
      @name = name
      @definition = FakeDefinition.new(children, "#{name} Definition", definition_id || object_id)
      @hidden = false
    end

    def hidden?
      hidden
    end

    def hidden=(value)
      @hidden = value
    end

    def valid?
      true
    end
  end

  FakeTarget = Struct.new(:entity, :instance_path)

  class FakeJob
    attr_reader :targets, :filename

    def initialize(targets, filename = 'test.obj')
      @targets = targets
      @filename = filename
    end

    def path(directory)
      File.join(directory, filename)
    end
  end

  class FakePlan
    attr_reader :jobs, :directory

    def initialize(jobs)
      @jobs = jobs
      @directory = 'output'
    end

    def empty?
      jobs.empty?
    end
  end

  class FakeModel
    attr_accessor :active_path
    attr_reader :selection, :export_calls, :operation_names, :abort_count

    def initialize(active_path: nil, selection: [])
      @active_path = active_path
      @selection = FakeSelection.new(selection)
      @export_calls = []
      @operation_names = []
      @abort_count = 0
    end

    def start_operation(name, *_args)
      @operation_names << name
      true
    end

    def abort_operation
      @abort_count += 1
      true
    end

    def export(path, options)
      @export_calls << {
        path: path,
        options: options.dup,
        selection: selection.to_a,
        active_path: active_path
      }
      true
    end
  end

  class FakeProgress
    attr_reader :finished

    def begin_export(_plan); end
    def job_running(_index, _job); end
    def job_exporting(_index, _job); end
    def job_complete(_index, _job); end
    def job_cancelled(_index, _job); end
    def job_failed(_index, _job, _message); end

    def finish(_plan, errors, success_count, cancelled:)
      @finished = { errors: errors, success_count: success_count, cancelled: cancelled }
    end
  end

  class NameMatcher
    def initialize(*names)
      @names = names
    end

    def match?(name)
      @names.include?(name)
    end
  end

  def test_context_can_select_nested_entity_while_active_path_stays_at_root
    parent = FakeEntity.new('Parent')
    nested = FakeEntity.new('Nested')
    original = FakeEntity.new('Original')
    model = FakeModel.new(active_path: [parent], selection: [original])
    session = SeoulSpaceObjExporter::ModelContextSession.new(model)

    session.start
    session.select([nested])

    assert_nil model.active_path
    assert_equal [nested], model.selection.to_a

    session.finish

    assert_equal [parent], model.active_path
    assert_equal [original], model.selection.to_a
  end

  def test_excluded_visibility_only_hides_matching_descendants_and_restores_them
    deep_poi = FakeEntity.new('POI Deep')
    included = FakeEntity.new('Furniture', [deep_poi])
    direct_poi = FakeEntity.new('POI Direct')
    root = FakeEntity.new('1F', [included, direct_poi])
    model = FakeModel.new
    session = SeoulSpaceObjExporter::ExcludedVisibilitySession.new(
      model,
      NameMatcher.new('POI Deep', 'POI Direct')
    )

    session.start
    session.prepare([FakeTarget.new(root, [root])])

    refute included.hidden?
    assert direct_poi.hidden?
    assert deep_poi.hidden?

    session.clear

    refute direct_poi.hidden?
    refute deep_poi.hidden?

    session.finish
    assert_equal 1, model.abort_count
  end

  def test_batch_export_selects_target_directly_at_model_root_and_uses_selection_only
    parent = FakeEntity.new('RM')
    floor = FakeEntity.new('1F RM')
    zone = FakeEntity.new('Zone')
    target = FakeTarget.new(zone, [parent, floor, zone])
    job = FakeJob.new([target], '1F_R1.obj')
    model = FakeModel.new(active_path: [parent, floor])
    progress = FakeProgress.new
    exporter = SeoulSpaceObjExporter::BatchExporter.new(
      model: model,
      plan: FakePlan.new([job]),
      progress: progress,
      timer: ->(&block) { block.call }
    )

    assert exporter.start

    call = model.export_calls.fetch(0)
    assert_nil call[:active_path]
    assert_equal [zone], call[:selection]
    assert_equal true, call[:options][:selectionset_only]
    assert_equal false, call[:options][:show_summary]
    assert_equal 1, progress.finished[:success_count]
    assert_empty progress.finished[:errors]
    assert_equal [parent, floor], model.active_path
  end

  def test_obj_export_adapter_validates_targets_and_calls_model_export
    entity = FakeEntity.new('Target')
    model = FakeModel.new
    adapter = SeoulSpaceObjExporter::ObjExportAdapter.new(
      model,
      { selectionset_only: true, texture_maps: true }
    )
    job = FakeJob.new([FakeTarget.new(entity, [entity])], '1F.obj')

    assert adapter.export(job, 'output')
    assert_equal File.join('output', '1F.obj'), model.export_calls[0][:path]
    assert_equal true, model.export_calls[0][:options][:selectionset_only]
    assert_equal true, model.export_calls[0][:options][:texture_maps]
  end
end
