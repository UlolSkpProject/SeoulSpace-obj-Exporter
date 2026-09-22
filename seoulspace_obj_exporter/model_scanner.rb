# frozen_string_literal: true
# encoding: UTF-8

require_relative 'scan_models'
require_relative 'model_entity_query'

module SeoulSpaceObjExporter
  class ModelScanner
    attr_reader :query

    def initialize(model, roots: {}, floor_names: FloorNameSettings.new,
                   excluded_elements: ExcludedElements.new, query: nil)
      @query = query || ModelEntityQuery.new(model)
      @roots = symbolize_roots(roots)
      @floor_names = floor_names
      @excluded_elements = excluded_elements
    end

    def scan
      candidates = []
      candidates << bounding_box_candidate(@roots[:bounding_box]) if @roots[:bounding_box]
      candidates.concat(structure_candidates(@roots[:modeling])) if @roots[:modeling]
      candidates.concat(rm_candidates(@roots[:rm])) if @roots[:rm]
      ScanResult.new(candidates)
    end

    private

    def symbolize_roots(roots)
      source = roots.respond_to?(:each_pair) ? roots : {}
      %i[bounding_box modeling rm].each_with_object({}) do |key, result|
        value = source[key] || source[key.to_s]
        result[key] = value if value
      end
    end

    def bounding_box_candidate(entity)
      transformation = entity.transformation
      visible = query.visible?(entity)
      excluded = excluded?(entity)
      target = target_for(entity, transformation, [entity])
      ScanCandidate.new(
        id: candidate_id(:bounding_box, entity), kind: :bounding_box, entity: entity,
        path: query.path_for([entity]), target: target,
        nodes: hierarchy_nodes(entity, transformation, [entity], :bounding_box, 1, visible, excluded),
        visible: visible, excluded: excluded
      )
    end

    def structure_candidates(root)
      query.container_children(root).filter_map do |floor_entity|
        floor = @floor_names.parse(query.display_name(floor_entity), :modeling)
        next unless floor

        transformation = root.transformation * floor_entity.transformation
        visible = query.visible?(root) && query.visible?(floor_entity)
        excluded = excluded?(floor_entity)
        target = target_for(floor_entity, transformation, [root, floor_entity])
        ScanCandidate.new(
          id: candidate_id(:structure, root, floor_entity), kind: :structure, entity: floor_entity,
          path: query.path_for([root, floor_entity]), floor: floor, target: target,
          nodes: hierarchy_nodes(floor_entity, transformation, [root, floor_entity], :structure, 1, visible, excluded),
          visible: visible, excluded: excluded
        )
      end
    end

    def rm_candidates(root)
      query.container_children(root).filter_map do |floor_entity|
        floor = @floor_names.parse(query.display_name(floor_entity), :rm)
        next unless floor

        path = [root, floor_entity]
        transformation = root.transformation * floor_entity.transformation
        visible = query.visible?(root) && query.visible?(floor_entity)
        excluded = excluded?(floor_entity)
        nodes = hierarchy_nodes(floor_entity, transformation, path, :rm, 1, visible, excluded)
        zone_targets = excluded ? [] : nodes.reject(&:excluded).map(&:target)
        direct_zones = query.container_children(floor_entity)
        fallback = zone_targets.empty? && direct_zones.empty? && !excluded
        target = target_for(floor_entity, transformation, path)
        zone_targets << target if fallback
        ScanCandidate.new(
          id: candidate_id(:rm, root, floor_entity), kind: :rm, entity: floor_entity,
          path: query.path_for(path), floor: floor, target: target, zone_targets: zone_targets,
          nodes: nodes, visible: visible, excluded: excluded, single_zone_fallback: fallback
        )
      end
    end

    def hierarchy_nodes(parent, parent_transform, path_entities, kind, depth, parent_visible, parent_excluded)
      query.container_children(parent).sort_by do |child|
        [query.natural_sort_key(query.display_name(child)), query.persistent_id(child)]
      end.map do |child|
        transformation = parent_transform * child.transformation
        child_path = path_entities + [child]
        visible = parent_visible && query.visible?(child)
        excluded = parent_excluded || excluded?(child)
        ScanNode.new(
          id: node_id(kind, child_path), entity: child, path: query.path_for([child]),
          target: target_for(child, transformation, child_path),
          children: depth < 2 ? hierarchy_nodes(child, transformation, child_path, kind, depth + 1, visible, excluded) : [],
          visible: visible, excluded: excluded
        )
      end
    end

    def target_for(entity, transformation, instance_path)
      ExportTarget.new(entity: entity, transformation: transformation, instance_path: instance_path)
    end

    def excluded?(entity)
      @excluded_elements.match?(query.display_name(entity))
    end

    def candidate_id(kind, *path)
      "#{kind}:#{path.map { |entity| query.persistent_id(entity) }.join(':')}"
    end

    def node_id(kind, path)
      "node:#{kind}:#{path.map { |entity| query.persistent_id(entity) }.join(':')}"
    end
  end
end
