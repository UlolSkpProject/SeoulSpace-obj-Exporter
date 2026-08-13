# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../seoulspace_obj_exporter/excluded_elements'
require_relative '../seoulspace_obj_exporter/export_sessions'

class VisibilityPlannerTest < Minitest::Test
  FakeTarget = Struct.new(:entity, :instance_path)
  FakeJob = Struct.new(:targets)
  FakeEntity = Struct.new(:name)

  class CountingQuery
    attr_reader :calls

    def initialize(root, children)
      @root = root
      @children = children
      @calls = Hash.new(0)
    end

    def roots
      [@root]
    end

    def children(entity)
      calls[entity] += 1
      @children.fetch(entity, [])
    end

    def display_name(entity)
      entity.name
    end

    def definition_key(entity)
      entity.object_id
    end
  end

  def test_roots_and_descendant_queries_are_cached_across_jobs
    root = FakeEntity.new('Root')
    included = FakeEntity.new('Included')
    excluded = FakeEntity.new('POI')
    query = CountingQuery.new(root, root => [included, excluded], included => [], excluded => [])
    target = FakeTarget.new(root, [root])
    jobs = [FakeJob.new([target]), FakeJob.new([target])]

    plans = SeoulSpaceObjExporter::VisibilityPlanner.new(
      model: Object.new,
      jobs: jobs,
      excluded_elements: SeoulSpaceObjExporter::ExcludedElements.new,
      query: query
    ).build

    assert_equal 2, plans.length
    assert_equal 1, query.calls[root]
    assert_equal 1, query.calls[included]
    assert plans.all? { |plan| plan[excluded] }
  end
end
