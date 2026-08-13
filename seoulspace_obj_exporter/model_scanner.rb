# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  ExportTarget = Struct.new(:entity, :transformation, :instance_path, keyword_init: true)
  ScanNode = Struct.new(:id, :entity, :path, :target, :children, :visible, :excluded, keyword_init: true)

  class ScanCandidate
    attr_reader :id, :kind, :entity, :path, :floor, :target, :zone_targets, :nodes, :export_targets, :visible,
                :excluded

    def initialize(id:, kind:, entity:, path:, floor: nil, target:, zone_targets: [], nodes: [], export_targets: nil,
                   visible: true, excluded: false)
      @id = id
      @kind = kind
      @entity = entity
      @path = path
      @floor = floor
      @target = target
      @zone_targets = zone_targets
      @nodes = nodes
      @export_targets = export_targets || [target]
      @visible = visible
      @excluded = excluded
    end

    def to_h
      payload = {
        id: id,
        kind: kind.to_s,
        path: path,
        name: display_name(entity),
        entity_type: entity_type(entity),
        solid: solid?(entity),
        visible: visible,
        excluded: excluded,
        item_count: nodes.empty? ? 1 : nodes.length,
        children: nodes.map { |node| node_to_h(node) }
      }
      payload[:floor] = floor.to_h if floor
      if kind == :rm
        payload[:zone_count] = zone_targets.length
        payload[:single_zone_fallback] = direct_zone_count.zero?
      end
      payload
    end

    def selected_for(selected_ids)
      return nil if excluded
      return self if selected_ids.include?(id)

      selected_nodes = selected_frontier(nodes, selected_ids)
      return nil if selected_nodes.empty?

      selected_targets = selected_nodes.map(&:target)
      self.class.new(
        id: id,
        kind: kind,
        entity: entity,
        path: path,
        floor: floor,
        target: target,
        zone_targets: kind == :rm ? selected_targets : zone_targets,
        nodes: nodes,
        export_targets: kind == :rm ? export_targets : selected_targets,
        visible: visible,
        excluded: excluded
      )
    end

    private

    def node_to_h(node)
      {
        id: node.id,
        path: node.path,
        name: display_name(node.entity),
        entity_type: entity_type(node.entity),
        solid: solid?(node.entity),
        visible: node.visible,
        excluded: node.excluded,
        children: node.children.map { |child| node_to_h(child) }
      }
    end

    def selected_frontier(items, selected_ids)
      items.flat_map do |node|
        if node.excluded
          []
        elsif selected_ids.include?(node.id)
          [node]
        else
          selected_frontier(node.children, selected_ids)
        end
      end
    end

    def direct_zone_count
      child_entities(entity).count { |child| container?(child) }
    end

    def display_name(item)
      name = item.respond_to?(:name) ? item.name.to_s.strip : ''
      return name unless name.empty?
      return item.definition.name.to_s if item.respond_to?(:definition)

      '(이름 없음)'
    end

    def entity_type(item)
      item.is_a?(Sketchup::Group) ? 'Group' : 'Component'
    end

    def solid?(item)
      item.respond_to?(:manifold?) && item.manifold? == true
    rescue StandardError
      false
    end

    def child_entities(item)
      return item.entities if item.respond_to?(:entities)
      return item.definition.entities if item.respond_to?(:definition)

      []
    end

    def container?(item)
      item.is_a?(Sketchup::Group) || item.is_a?(Sketchup::ComponentInstance)
    end
  end

  class ScanResult
    attr_reader :candidates

    def initialize(candidates)
      @candidates = candidates
      @candidate_by_id = candidates.each_with_object({}) { |candidate, index| index[candidate.id] = candidate }
    end

    def selected(ids)
      selected_ids = Array(ids).map(&:to_s).to_h { |id| [id, true] }
      candidates.filter_map { |candidate| candidate.selected_for(selected_ids) }
    end

    def payload
      grouped = candidates.group_by(&:kind)
      {
        bounding_boxes: Array(grouped[:bounding_box]).map(&:to_h),
        structures: floor_sorted(grouped[:structure]).map(&:to_h),
        rm_floors: floor_sorted(grouped[:rm]).map(&:to_h),
        summary: {
          bounding_box_count: Array(grouped[:bounding_box]).length,
          structure_count: Array(grouped[:structure]).length,
          rm_floor_count: Array(grouped[:rm]).length,
          rm_zone_count: Array(grouped[:rm]).sum { |candidate| candidate.zone_targets.length }
        }
      }
    end

    private

    def floor_sorted(items)
      Array(items).sort_by { |candidate| candidate.floor.sort_key + [candidate.path.downcase] }
    end
  end

  class ModelScanner
    def initialize(model, group_aliases: GroupAliases.new, floor_names: FloorNameSettings.new,
                   excluded_elements: ExcludedElements.new)
      @model = model
      @group_aliases = group_aliases
      @floor_names = floor_names
      @excluded_elements = excluded_elements
    end

    def scan
      candidates = []
      root_containers.each do |root|
        root_transform = root.transformation
        root_name = display_name(root)

        if @group_aliases.match?(:bounding_box, root_name)
          candidates << candidate_for_bounding_box(root, root_transform)
        elsif @group_aliases.match?(:modeling, root_name)
          candidates.concat(structure_candidates(root, root_transform))
        elsif @group_aliases.match?(:rm, root_name)
          candidates.concat(rm_candidates(root, root_transform))
        end
      end
      ScanResult.new(candidates)
    end

    private

    def candidate_for_bounding_box(entity, transformation)
      visible = entity_visible?(entity)
      excluded = @excluded_elements.match?(display_name(entity))
      target = ExportTarget.new(entity: entity, transformation: transformation, instance_path: [entity])
      ScanCandidate.new(
        id: candidate_id(:bounding_box, entity),
        kind: :bounding_box,
        entity: entity,
        path: path_for([entity]),
        target: target,
        nodes: hierarchy_nodes(entity, transformation, [entity], :bounding_box, 1, visible, excluded),
        visible: visible,
        excluded: excluded
      )
    end

    def structure_candidates(root, root_transform)
      container_children(root).filter_map do |floor_entity|
        floor = @floor_names.parse(display_name(floor_entity), :modeling)
        next unless floor

        transformation = root_transform * floor_entity.transformation
        visible = entity_visible?(root) && entity_visible?(floor_entity)
        excluded = @excluded_elements.match?(display_name(floor_entity))
        target = ExportTarget.new(
          entity: floor_entity,
          transformation: transformation,
          instance_path: [root, floor_entity]
        )
        ScanCandidate.new(
          id: candidate_id(:structure, root, floor_entity),
          kind: :structure,
          entity: floor_entity,
          path: path_for([root, floor_entity]),
          floor: floor,
          target: target,
          nodes: hierarchy_nodes(
            floor_entity, transformation, [root, floor_entity], :structure, 1, visible, excluded
          ),
          visible: visible,
          excluded: excluded
        )
      end
    end

    def rm_candidates(root, root_transform)
      container_children(root).filter_map do |floor_entity|
        floor = @floor_names.parse(display_name(floor_entity), :rm)
        next unless floor

        floor_transform = root_transform * floor_entity.transformation
        visible = entity_visible?(root) && entity_visible?(floor_entity)
        excluded = @excluded_elements.match?(display_name(floor_entity))
        nodes = hierarchy_nodes(floor_entity, floor_transform, [root, floor_entity], :rm, 1, visible, excluded)
        zone_targets = excluded ? [] : nodes.reject(&:excluded).map(&:target)
        has_unfiltered_zones = child_entities(floor_entity).any? { |child| container?(child) }
        if zone_targets.empty? && !has_unfiltered_zones && !excluded
          zone_targets << ExportTarget.new(
            entity: floor_entity,
            transformation: floor_transform,
            instance_path: [root, floor_entity]
          )
        end

        ScanCandidate.new(
          id: candidate_id(:rm, root, floor_entity),
          kind: :rm,
          entity: floor_entity,
          path: path_for([root, floor_entity]),
          floor: floor,
          target: ExportTarget.new(
            entity: floor_entity,
            transformation: floor_transform,
            instance_path: [root, floor_entity]
          ),
          zone_targets: zone_targets,
          nodes: nodes,
          visible: visible,
          excluded: excluded
        )
      end
    end

    def root_containers
      @model.entities.select { |entity| container?(entity) }
    end

    def container_children(entity)
      child_entities(entity).select { |child| container?(child) }
    end

    def child_entities(entity)
      return entity.entities if entity.respond_to?(:entities)
      return entity.definition.entities if entity.respond_to?(:definition)

      []
    end

    def container?(entity)
      entity.is_a?(Sketchup::Group) || entity.is_a?(Sketchup::ComponentInstance)
    end

    def display_name(entity)
      name = entity.respond_to?(:name) ? entity.name.to_s.strip : ''
      return name unless name.empty?
      return entity.definition.name.to_s.strip if entity.respond_to?(:definition)

      ''
    end

    def path_for(entities)
      entities.map { |entity| display_name(entity).empty? ? '(이름 없음)' : display_name(entity) }.join('/')
    end

    def candidate_id(kind, *instance_path)
      path_ids = instance_path.map(&:persistent_id).join(':')
      "#{kind}:#{path_ids}"
    end

    def hierarchy_nodes(parent, parent_transform, path_entities, kind, depth = 1, parent_visible = true,
                        parent_excluded = false)
      container_children(parent).sort_by do |child|
        [natural_sort_key(display_name(child)), child.persistent_id]
      end.map do |child|
        transformation = parent_transform * child.transformation
        child_path = path_entities + [child]
        visible = parent_visible && entity_visible?(child)
        excluded = parent_excluded || @excluded_elements.match?(display_name(child))
        ScanNode.new(
          id: node_id(kind, child_path),
          entity: child,
          path: path_for([child]),
          target: ExportTarget.new(entity: child, transformation: transformation, instance_path: child_path),
          children: depth < 2 ? hierarchy_nodes(
            child, transformation, child_path, kind, depth + 1, visible, excluded
          ) : [],
          visible: visible,
          excluded: excluded
        )
      end
    end

    def node_id(kind, instance_path)
      path_ids = instance_path.map(&:persistent_id).join(':')
      "node:#{kind}:#{path_ids}"
    end

    def entity_visible?(entity)
      return false if entity.respond_to?(:hidden?) && entity.hidden?

      layer = entity.respond_to?(:layer) ? entity.layer : nil
      return false if layer && layer.respond_to?(:visible?) && !layer.visible?

      true
    rescue StandardError
      true
    end

    def natural_sort_key(value)
      value.to_s.downcase.gsub(/\d+/) { |digits| format('%010d', digits.to_i) }
    end
  end
end
