# frozen_string_literal: true

require 'minitest/autorun'
require 'ostruct'

require_relative '../seoulspace_obj_exporter/floor_name'
require_relative '../seoulspace_obj_exporter/floor_name_settings'
require_relative '../seoulspace_obj_exporter/export_plan'

class ExportPlanTest < Minitest::Test
  def test_each_rm_internal_zone_becomes_an_export_job
    first_floor = SeoulSpaceObjExporter::FloorName.parse('1F')
    basement = SeoulSpaceObjExporter::FloorName.parse('B1')
    candidates = [
      candidate(:rm, first_floor, 'whole-1f', './RM/1F RM', %w[1f-zone-1 1f-zone-2 1f-zone-3]),
      candidate(:rm, basement, 'whole-b1', './RM/B1 RM', %w[b1-zone-1 b1-zone-2])
    ]

    jobs = build_plan(candidates).jobs

    assert_equal 5, jobs.length
    assert_equal %w[B1_R1.obj B1_R2.obj 1F_R1.obj 1F_R2.obj 1F_R3.obj], jobs.map(&:filename)
    assert_equal %w[b1-zone-1 b1-zone-2 1f-zone-1 1f-zone-2 1f-zone-3], jobs.map { |job| job.targets.fetch(0) }
    assert jobs.all? { |job| job.targets.length == 1 }
  end

  def test_multiple_candidates_for_same_floor_number_all_internal_zones_in_order
    floor = SeoulSpaceObjExporter::FloorName.parse('1F')
    candidates = [
      candidate(:rm, floor, 'whole-floor-b', './RM/F01 RM', %w[b1]),
      candidate(:rm, floor, 'whole-floor-a', './RM/01F RM', %w[a1 a2])
    ]

    jobs = build_plan(candidates).jobs

    assert_equal %w[1F_R1.obj 1F_R2.obj 1F_R3.obj], jobs.map(&:filename)
    assert_equal %w[a1 a2 b1], jobs.map { |job| job.targets.fetch(0) }
  end

  def test_separate_special_floors_get_distinct_export_names
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      special: { lobby_enabled: true, lobby_mode: 'separate', roof_enabled: true, roof_floor: 5 }
    )
    candidates = [
      candidate(:structure, settings.parse('LB', :modeling), 'lobby', './Modeling/LB', []),
      candidate(:structure, settings.parse('1F', :modeling), 'ground', './Modeling/1F', []),
      candidate(:structure, settings.parse('RF', :modeling), 'roof', './Modeling/RF', []),
      candidate(:rm, settings.parse('RF RM', :rm), 'roof-rm', './RM/RF RM', %w[roof-zone])
    ]

    assert_equal %w[LB.obj 1F.obj RF.obj RF_R1.obj], build_plan(candidates).jobs.map(&:filename)
  end

  def test_floor_export_order_is_basement_lobby_ground_roof
    settings = SeoulSpaceObjExporter::FloorNameSettings.new(
      special: { lobby_enabled: true, lobby_mode: 'separate', roof_enabled: true, roof_floor: 0 }
    )
    candidates = [
      candidate(:structure, settings.parse('RF', :modeling), 'roof', './Modeling/RF', []),
      candidate(:structure, settings.parse('1F', :modeling), 'ground', './Modeling/1F', []),
      candidate(:structure, settings.parse('LB', :modeling), 'lobby', './Modeling/LB', []),
      candidate(:structure, settings.parse('B1', :modeling), 'basement', './Modeling/B1', [])
    ]

    assert_equal %w[B1.obj LB.obj 1F.obj RF.obj], build_plan(candidates).jobs.map(&:filename)
  end

  private

  def candidate(kind, floor, target, path, zone_targets)
    OpenStruct.new(
      id: "#{kind}:#{target}",
      kind: kind,
      floor: floor,
      target: target,
      export_targets: [target],
      zone_targets: zone_targets,
      path: path
    )
  end

  def build_plan(candidates)
    SeoulSpaceObjExporter::ExportPlan.build(candidates, '.')
  end
end
