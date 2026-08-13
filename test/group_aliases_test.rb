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

    assert_equal ['외곽', 'Boundary'], aliases.payload[:bounding_box]
    assert aliases.match?(:bounding_box, '외-곽')
    assert aliases.match?(:modeling, 'structure')
    assert aliases.match?(:rm, 'ROOMS')
  end

  def test_empty_category_falls_back_to_defaults
    aliases = SeoulSpaceObjExporter::GroupAliases.new('rm' => [])

    assert_equal ['RM'], aliases.payload[:rm]
  end
end
