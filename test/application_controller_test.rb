# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../seoulspace_obj_exporter/name_rules'
require_relative '../seoulspace_obj_exporter/excluded_elements'
require_relative '../seoulspace_obj_exporter/floor_name'
require_relative '../seoulspace_obj_exporter/floor_name_settings'
require_relative '../seoulspace_obj_exporter/export_options'
require_relative '../seoulspace_obj_exporter/extension_settings'
require_relative '../seoulspace_obj_exporter/scan_models'
require_relative '../seoulspace_obj_exporter/selection_resolver'
require_relative '../seoulspace_obj_exporter/export_plan'
require_relative '../seoulspace_obj_exporter/application_controller'

module Sketchup
  class Group
    attr_reader :name, :persistent_id

    def initialize(name, persistent_id)
      @name = name
      @persistent_id = persistent_id
    end

    def valid?
      true
    end
  end unless const_defined?(:Group)
end

class ApplicationControllerTest < Minitest::Test
  class MemoryStorage
    attr_reader :value

    def read_default(*args)
      args.fetch(2)
    end

    def write_default(_section, _key, value)
      @value = value
      true
    end
  end

  class FakeReview
    attr_reader :reviews, :resolutions, :errors, :root_options

    def initialize
      @reviews = []
      @resolutions = []
      @errors = []
      @root_options = []
    end

    def render_review(payload)
      reviews << payload
    end

    def apply_selection_resolution(payload)
      resolutions << payload
    end

    def show_error(message)
      errors << message
    end

    def show_root_group_options(payload)
      root_options << payload
    end
  end

  class RootModel
    attr_reader :entities

    def initialize(roots, lookup = nil)
      @entities = roots
      @lookup = lookup || roots
    end

    def find_entity_by_persistent_id(id)
      @lookup.find { |entity| entity.persistent_id == id }
    end
  end

  class TestController < SeoulSpaceObjExporter::ApplicationController
    attr_reader :rescan_count

    private

    def rescan
      @rescan_count = (rescan_count || 0) + 1
      @scan_sequence = @scan_sequence.to_i + 1
      @scan_token = "scan-#{@scan_sequence}"
      @scan_result ||= SeoulSpaceObjExporter::ScanResult.new([])
    end

    def review_payload
      { scan_token: @scan_token }
    end
  end

  def test_every_settings_section_saves_and_rescans
    storage = MemoryStorage.new
    review = FakeReview.new
    controller = TestController.new(model_provider: -> { Object.new }, storage: storage)
    controller.instance_variable_set(:@review_dialog, review)

    controller.update_settings('export', { units: 'cm', swap_yz: false })
    controller.update_settings('floors', {
      floor_names: SeoulSpaceObjExporter::FloorNameSettings.new.payload
    })
    controller.update_settings('exclusions', {
      excluded_elements: [{ value: 'POI', match_type: 'contains', enabled: true }]
    })

    assert_equal 3, controller.rescan_count
    assert_equal 3, review.reviews.length
    assert_equal 5, JSON.parse(storage.value)['settings_version']
  end

  def test_root_group_options_only_include_current_top_level_groups
    first = Sketchup::Group.new('첫 번째', 11)
    second = Sketchup::Group.new('', 12)
    child = Sketchup::Group.new('하위', 13)
    model = RootModel.new([first, second], [first, second, child])
    review = FakeReview.new
    controller = TestController.new(model_provider: -> { model }, storage: MemoryStorage.new)
    controller.instance_variable_set(:@review_dialog, review)

    controller.root_group_options('modeling')

    payload = review.root_options.last
    assert_equal 'modeling', payload[:role]
    assert_equal %w[11 12], payload[:options].map { |item| item[:id] }
    assert_equal ['첫 번째', '(이름 없음)'], payload[:options].map { |item| item[:name] }
    refute payload[:options].any? { |item| item[:id] == '13' }
  end

  def test_bounding_box_and_modeling_cannot_share_same_root
    top = Sketchup::Group.new('Root', 301)
    model = RootModel.new([top])
    review = FakeReview.new
    controller = TestController.new(model_provider: -> { model }, storage: MemoryStorage.new)
    controller.instance_variable_set(:@review_dialog, review)

    controller.select_root_group('bounding_box', '301')
    controller.select_root_group('modeling', '301')

    selected = controller.instance_variable_get(:@root_groups)
    assert_same top, selected[:bounding_box]
    refute selected.key?(:modeling)
    assert_match(/서로 다른 최상위 Group/, review.errors.last)
  end

  def test_root_group_selection_uses_persistent_id_and_rejects_non_top_level_group
    top = Sketchup::Group.new('아무 이름', 101)
    child = Sketchup::Group.new('Modeling', 202)
    model = RootModel.new([top], [top, child])
    review = FakeReview.new
    controller = TestController.new(model_provider: -> { model }, storage: MemoryStorage.new)
    controller.instance_variable_set(:@review_dialog, review)

    controller.select_root_group('modeling', '101')

    selected = controller.instance_variable_get(:@root_groups)
    assert_same top, selected[:modeling]
    assert_equal 1, review.reviews.length

    controller.select_root_group('rm', '202')

    refute selected.key?(:rm)
    assert_match(/최상위 Group/, review.errors.last)
  end

  def test_selection_resolution_rejects_stale_token_and_reports_current_counts
    review = FakeReview.new
    controller = TestController.new(model_provider: -> { Object.new }, storage: MemoryStorage.new)
    controller.instance_variable_set(:@review_dialog, review)
    candidate = candidate_fixture
    controller.instance_variable_set(:@scan_result, SeoulSpaceObjExporter::ScanResult.new([candidate]))
    controller.instance_variable_set(:@scan_token, 'scan-4')

    controller.resolve_selection('scan-old', 1, [candidate.id])
    controller.resolve_selection('scan-4', 2, [candidate.id])

    refute review.resolutions[0][:valid]
    assert review.resolutions[1][:valid]
    assert_equal 1, review.resolutions[1].dig(:summary, :structure_count)
    assert_equal [candidate.id], review.resolutions[1][:frontier_ids]
  end

  private

  def candidate_fixture
    floor = SeoulSpaceObjExporter::FloorName.new(:ground, 1)
    target = SeoulSpaceObjExporter::ExportTarget.new(entity: Object.new, instance_path: [])
    SeoulSpaceObjExporter::ScanCandidate.new(
      id: 'structure:1', kind: :structure, entity: Object.new,
      path: 'Modeling/1F', floor: floor, target: target
    )
  end
end
