# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/model_scanner'

class HierarchicalSelectionTest < Minitest::Test
  def test_checked_parent_covers_its_checked_descendants
    candidate = structure_candidate

    selected = candidate.selected_for(selection('node-a', 'node-a-1', 'node-b'))

    assert_equal %w[target-a target-b], selected.export_targets
  end

  def test_partial_tree_selection_uses_the_selected_frontier
    candidate = structure_candidate

    selected = candidate.selected_for(selection('node-a-1', 'node-b'))

    assert_equal %w[target-a-1 target-b], selected.export_targets
  end

  def test_root_selection_keeps_original_whole_group_target
    candidate = structure_candidate

    selected = candidate.selected_for(selection('candidate-root', 'node-a-1'))

    assert_same candidate, selected
    assert_equal ['target-root'], selected.export_targets
  end

  def test_rm_partial_selection_replaces_zone_targets
    candidate = structure_candidate(kind: :rm)

    selected = candidate.selected_for(selection('node-a-1', 'node-b'))

    assert_equal %w[target-a-1 target-b], selected.zone_targets
  end

  def test_excluded_nodes_cannot_be_selected_even_if_id_is_submitted
    candidate = structure_candidate(exclude_node_b: true)

    selected = candidate.selected_for(selection('node-a', 'node-b'))

    assert_equal ['target-a'], selected.export_targets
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
      target: 'target-root',
      zone_targets: %w[target-a target-b],
      nodes: [node_a, node_b]
    )
  end

  def selection(*ids)
    ids.to_h { |id| [id, true] }
  end
end
