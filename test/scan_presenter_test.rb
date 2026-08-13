# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../seoulspace_obj_exporter/floor_name'
require_relative '../seoulspace_obj_exporter/scan_models'
require_relative '../seoulspace_obj_exporter/scan_presenter'

class ScanPresenterTest < Minitest::Test
  FakeEntity = Struct.new(:name, :type, :solid)
  FakeQuery = Struct.new(:unused) do
    def display_name(entity, fallback: '')
      entity.name.empty? ? fallback : entity.name
    end

    def entity_type(entity)
      entity.type
    end

    def solid?(entity)
      entity.solid
    end
  end

  def test_presenter_owns_ui_serialization_and_summary
    entity = FakeEntity.new('RM Floor', 'Group', true)
    target = SeoulSpaceObjExporter::ExportTarget.new(entity: entity, instance_path: [entity])
    candidate = SeoulSpaceObjExporter::ScanCandidate.new(
      id: 'rm:1', kind: :rm, entity: entity, path: 'RM/1F',
      floor: SeoulSpaceObjExporter::FloorName.new(:ground, 1), target: target,
      zone_targets: [target], single_zone_fallback: true
    )

    payload = SeoulSpaceObjExporter::ScanPresenter.new(
      SeoulSpaceObjExporter::ScanResult.new([candidate]), FakeQuery.new
    ).payload

    assert_equal 1, payload[:summary][:rm_floor_count]
    assert_equal 1, payload[:summary][:rm_zone_count]
    assert payload[:rm_floors][0][:solid]
    assert payload[:rm_floors][0][:single_zone_fallback]
  end
end
