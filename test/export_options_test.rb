# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/export_options'

class ExportOptionsTest < Minitest::Test
  def test_requested_defaults
    assert_equal(
      {
        units: 'm',
        triangulated_faces: false,
        doublesided_faces: false,
        edges: false,
        texture_maps: true,
        swap_yz: true
      },
      SeoulSpaceObjExporter::ExportOptions.new.payload
    )
  end

  def test_valid_user_options_are_forwarded_with_required_internal_options
    options = SeoulSpaceObjExporter::ExportOptions.new(
      'units' => 'cm',
      'triangulated_faces' => true,
      'texture_maps' => false
    ).exporter_options

    assert_equal 'cm', options[:units]
    assert options[:triangulated_faces]
    refute options[:texture_maps]
    assert options[:selectionset_only]
    refute options[:show_summary]
  end

  def test_unknown_values_and_keys_are_rejected
    options = SeoulSpaceObjExporter::ExportOptions.new(
      'units' => 'parsecs',
      'selectionset_only' => false,
      'swap_yz' => false
    ).exporter_options

    assert_equal 'm', options[:units]
    assert options[:selectionset_only]
    refute options[:swap_yz]
  end
end
