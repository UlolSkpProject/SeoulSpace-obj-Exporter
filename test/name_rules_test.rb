# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../seoulspace_obj_exporter/name_rules'

class NameRulesTest < Minitest::Test
  def test_all_match_types_share_one_normalizer
    rules = SeoulSpaceObjExporter::NameRuleSet.new([
      { value: 'Exact Name', match_type: 'exact', enabled: true },
      { value: 'POI', match_type: 'contains', enabled: true },
      { value: 'TMP', match_type: 'starts_with', enabled: true },
      { value: 'Guide', match_type: 'ends_with', enabled: true }
    ])

    assert rules.match?('exact_name')
    assert rules.match?('Fire-POI Object')
    assert rules.match?('TMP Wall')
    assert rules.match?('Fire Guide')
  end

  def test_rules_deduplicate_by_normalized_value_and_match_type
    rules = SeoulSpaceObjExporter::NameRuleSet.new([
      { value: 'A B', match_type: 'exact', enabled: true },
      { value: 'a_b', match_type: 'exact', enabled: false },
      { value: 'A-B', match_type: 'contains', enabled: true }
    ])

    assert_equal 2, rules.payload.length
    assert_equal %w[exact contains], rules.payload.map { |rule| rule[:match_type] }
  end

  def test_schema_has_labels_for_every_supported_type
    schema = SeoulSpaceObjExporter::NameRuleSet.schema

    assert_equal SeoulSpaceObjExporter::NameRule::MATCH_TYPES, schema.map { |item| item[:value] }
    assert schema.all? { |item| !item[:label].empty? }
  end
end
