# frozen_string_literal: true

require 'minitest/autorun'
require 'ostruct'

require_relative '../seoulspace_obj_exporter/floor_name'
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
    assert_equal %w[1F_R1.obj 1F_R2.obj 1F_R3.obj B1_R1.obj B1_R2.obj], jobs.map(&:filename)
    assert_equal %w[1f-zone-1 1f-zone-2 1f-zone-3 b1-zone-1 b1-zone-2], jobs.map { |job| job.targets.fetch(0) }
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
    scan_result = Object.new
    scan_result.define_singleton_method(:selected) { |_ids| candidates }
    SeoulSpaceObjExporter::ExportPlan.build(scan_result, [], '.')
  end
end
