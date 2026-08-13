# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/excluded_elements'

class ExcludedElementsTest < Minitest::Test
  def test_legacy_names_become_enabled_exact_rules
    excluded = SeoulSpaceObjExporter::ExcludedElements.new([' 가구 ', '가_구', 'Temporary'])

    assert_equal [
      { value: '가구', match_type: 'exact', enabled: true },
      { value: 'Temporary', match_type: 'exact', enabled: true }
    ], excluded.payload
    assert excluded.match?('가-구')
    assert excluded.match?(' temporary ')
    refute excluded.match?('Wall')
  end

  def test_all_four_match_types_and_multiple_enabled_rules
    excluded = SeoulSpaceObjExporter::ExcludedElements.new([
      { value: 'Exact', match_type: 'exact', enabled: true },
      { value: 'POI', match_type: 'contains', enabled: true },
      { value: 'TMP', match_type: 'starts_with', enabled: true },
      { value: 'Guide', match_type: 'ends_with', enabled: true }
    ])

    assert excluded.match?('Exact')
    assert excluded.match?('Fire POI Object')
    assert excluded.match?('TMP Wall')
    assert excluded.match?('Fire Guide')
    refute excluded.match?('Exact Copy')
  end

  def test_default_rule_excludes_names_containing_poi
    excluded = SeoulSpaceObjExporter::ExcludedElements.new

    assert_equal [
      { value: 'POI', match_type: 'contains', enabled: true }
    ], excluded.payload
    assert excluded.match?('POI')
    assert excluded.match?('소방 POI')
    refute excluded.match?('Wall')
  end
end
