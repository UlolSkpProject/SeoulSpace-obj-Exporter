# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/group_aliases'

class GroupAliasesTest < Minitest::Test
  def test_defaults_match_existing_root_group_names
    aliases = SeoulSpaceObjExporter::GroupAliases.new

    assert aliases.match?(:bounding_box, 'BB')
    assert aliases.match?(:bounding_box, 'bounding box')
    assert aliases.match?(:modeling, 'MODELING')
    assert aliases.match?(:modeling, '모델링')
    assert aliases.match?(:modeling, 'MD')
    assert aliases.match?(:rm, 'RM')
  end

  def test_custom_aliases_are_trimmed_and_deduplicated_by_scanner_rules
    aliases = SeoulSpaceObjExporter::GroupAliases.new(
      'bounding_box' => [' 외곽 ', '외_곽', 'Boundary'],
      'modeling' => ['Structure'],
      'rm' => ['Rooms']
    )

    assert_equal [
      { value: '외곽', match_type: 'exact', enabled: true },
      { value: 'Boundary', match_type: 'exact', enabled: true }
    ], aliases.payload[:bounding_box]
    assert aliases.match?(:bounding_box, '외-곽')
    assert aliases.match?(:modeling, 'structure')
    assert aliases.match?(:rm, 'ROOMS')
  end

  def test_empty_category_disables_matching_for_that_group_type
    aliases = SeoulSpaceObjExporter::GroupAliases.new('rm' => [])

    assert_empty aliases.payload[:rm]
    refute aliases.match?(:rm, 'RM')
  end

  def test_rules_support_all_match_types_and_individual_activation
    aliases = SeoulSpaceObjExporter::GroupAliases.new(
      bounding_box: [
        { value: 'Exact', match_type: 'exact', enabled: true },
        { value: 'Box', match_type: 'contains', enabled: true }
      ],
      modeling: [
        { value: 'Model', match_type: 'starts_with', enabled: true },
        { value: 'Structure', match_type: 'ends_with', enabled: true }
      ],
      rm: [{ value: 'Room', match_type: 'contains', enabled: false }]
    )

    assert aliases.match?(:bounding_box, 'Exact')
    assert aliases.match?(:bounding_box, 'Main Box Group')
    assert aliases.match?(:modeling, 'Model 01')
    assert aliases.match?(:modeling, 'Steel Structure')
    refute aliases.match?(:rm, 'Room 01')
  end

  def test_all_extension_defaults_are_enabled_exact_rules
    payload = SeoulSpaceObjExporter::GroupAliases.new.payload

    assert payload.values.flatten.all? { |rule| rule[:enabled] }
    assert payload.values.flatten.all? { |rule| rule[:match_type] == 'exact' }
  end
end
