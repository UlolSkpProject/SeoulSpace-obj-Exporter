# frozen_string_literal: true

module SeoulSpaceObjExporter
  ExportTarget = Struct.new(:entity, :transformation, :instance_path, keyword_init: true)
  ScanNode = Struct.new(:id, :entity, :path, :target, :children, :visible, :excluded, keyword_init: true)

  class ScanCandidate
    attr_reader :id, :kind, :entity, :path, :floor, :target, :zone_targets, :nodes, :export_targets, :visible,
                :excluded, :single_zone_fallback

    def initialize(id:, kind:, entity:, path:, floor: nil, target:, zone_targets: [], nodes: [], export_targets: nil,
                   visible: true, excluded: false, single_zone_fallback: false)
      @id = id
      @kind = kind
      @entity = entity
      @path = path
      @floor = floor
      @target = target
      @zone_targets = zone_targets.freeze
      @nodes = nodes.freeze
      @export_targets = (export_targets || [target]).freeze
      @visible = visible
      @excluded = excluded
      @single_zone_fallback = single_zone_fallback
    end
  end

  class ScanResult
    attr_reader :candidates

    def initialize(candidates)
      @candidates = candidates.freeze
    end
  end

  class ResolvedCandidate
    attr_reader :id, :kind, :path, :floor, :export_targets, :zone_targets

    def initialize(candidate, export_targets:, zone_targets:)
      @id = candidate.id
      @kind = candidate.kind
      @path = candidate.path
      @floor = candidate.floor
      @export_targets = export_targets.freeze
      @zone_targets = zone_targets.freeze
    end
  end

  class SelectionResolution
    attr_reader :candidates, :frontier_ids, :root_summaries

    def initialize(candidates:, frontier_ids:, root_summaries:)
      @candidates = candidates.freeze
      @frontier_ids = frontier_ids.freeze
      @root_summaries = root_summaries.freeze
    end
  end
end
