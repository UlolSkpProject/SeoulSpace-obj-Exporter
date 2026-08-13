# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/model_scanner'
require_relative '../seoulspace_obj_exporter/selection_resolver'
require_relative '../seoulspace_obj_exporter/export_plan'
require_relative '../seoulspace_obj_exporter/floor_name'

class HierarchicalSelectionTest < Minitest::Test
  def test_checked_parent_covers_its_checked_descendants
    candidate = structure_candidate

    selected = resolve(candidate, 'node-a', 'node-a-1', 'node-b')

    assert_equal %w[target-a target-b], selected.export_targets
  end

  def test_partial_tree_selection_uses_the_selected_frontier
    candidate = structure_candidate

    selected = resolve(candidate, 'node-a-1', 'node-b')

    assert_equal %w[target-a-1 target-b], selected.export_targets
  end

  def test_root_selection_keeps_original_whole_group_target
    candidate = structure_candidate

    selected = resolve(candidate, 'candidate-root', 'node-a-1')

    assert_equal ['target-root'], selected.export_targets
  end

  def test_rm_partial_selection_replaces_zone_targets
    candidate = structure_candidate(kind: :rm)

    selected = resolve(candidate, 'node-a-1', 'node-b')

    assert_equal %w[target-a-1 target-b], selected.zone_targets
  end

  def test_excluded_nodes_cannot_be_selected_even_if_id_is_submitted
    candidate = structure_candidate(exclude_node_b: true)

    selected = resolve(candidate, 'node-a', 'node-b')

    assert_equal ['target-a'], selected.export_targets
  end

  def test_unknown_ids_are_ignored_and_frontier_is_canonical
    candidate = structure_candidate
    resolution = resolver(candidate).resolve(%w[unknown node-a node-a-1 node-b])

    assert_equal %w[node-a node-b], resolution.frontier_ids
    assert_equal 2, resolution.root_summaries['candidate-root']
  end

  def test_export_plan_summary_uses_the_same_resolved_candidates
    candidate = structure_candidate(kind: :rm)
    resolution = resolver(candidate).resolve(%w[node-a-1 node-b])
    plan = SeoulSpaceObjExporter::ExportPlan.build(resolution, '.')
    summary = SeoulSpaceObjExporter::ExportPlan.summary_for(resolution)

    assert_equal plan.jobs.length, summary[:total]
    assert_equal 2, summary[:rm_zone_count]
  end

  private

  def structure_candidate(kind: :structure, exclude_node_b: false)
    child = SeoulSpaceObjExporter::ScanNode.new(
      id: 'node-a-1', entity: Object.new, path: 'A/A1', target: 'target-a-1', children: [], excluded: false
    )
    node_a = SeoulSpaceObjExporter::ScanNode.new(
      id: 'node-a', entity: Object.new, path: 'A', target: 'target-a', children: [child], excluded: false
    )
    node_b = SeoulSpaceObjExporter::ScanNode.new(
      id: 'node-b', entity: Object.new, path: 'B', target: 'target-b', children: [], excluded: exclude_node_b
    )
    SeoulSpaceObjExporter::ScanCandidate.new(
      id: 'candidate-root',
      kind: kind,
      entity: Object.new,
      path: 'Root',
      floor: SeoulSpaceObjExporter::FloorName.new(:ground, 1),
      target: 'target-root',
      zone_targets: %w[target-a target-b],
      nodes: [node_a, node_b]
    )
  end

  def resolve(candidate, *ids)
    result = resolver(candidate).resolve(ids)
    result.candidates.fetch(0)
  end

  def resolver(candidate)
    SeoulSpaceObjExporter::SelectionResolver.new(SeoulSpaceObjExporter::ScanResult.new([candidate]))
  end
end
