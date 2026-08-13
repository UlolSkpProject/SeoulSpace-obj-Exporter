# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  ExportTarget = Struct.new(:entity, :transformation, keyword_init: true)

  class ScanCandidate
    attr_reader :id, :kind, :entity, :path, :floor, :target, :zone_targets

    def initialize(id:, kind:, entity:, path:, floor: nil, target:, zone_targets: [])
      @id = id
      @kind = kind
      @entity = entity
      @path = path
      @floor = floor
      @target = target
      @zone_targets = zone_targets
    end

    def to_h
      payload = {
        id: id,
        kind: kind.to_s,
        path: path,
        name: display_name(entity),
        entity_type: entity_type(entity),
        solid: solid?(entity)
      }
      payload[:floor] = floor.to_h if floor
      if kind == :rm
        payload[:zone_count] = zone_targets.length
        payload[:single_zone_fallback] = direct_zone_count.zero?
      end
      payload
    end

    private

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
      Array(ids).filter_map { |id| @candidate_by_id[id.to_s] }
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
    ROOT_BOUNDING_BOX_NAMES = %w[bb boundingbox].freeze
    ROOT_MODELING_NAMES = %w[modeling 모델링].freeze

    def initialize(model)
      @model = model
    end

    def scan
      candidates = []
      root_containers.each do |root|
        root_transform = root.transformation
        normalized_name = normalize_root_name(display_name(root))

        if ROOT_BOUNDING_BOX_NAMES.include?(normalized_name)
          candidates << candidate_for_bounding_box(root, root_transform)
        elsif ROOT_MODELING_NAMES.include?(normalized_name)
          candidates.concat(structure_candidates(root, root_transform))
        elsif normalized_name == 'rm'
          candidates.concat(rm_candidates(root, root_transform))
        end
      end
      ScanResult.new(candidates)
    end

    private

    def candidate_for_bounding_box(entity, transformation)
      ScanCandidate.new(
        id: candidate_id(:bounding_box, entity),
        kind: :bounding_box,
        entity: entity,
        path: path_for([entity]),
        target: ExportTarget.new(entity: entity, transformation: transformation)
      )
    end

    def structure_candidates(root, root_transform)
      container_children(root).filter_map do |floor_entity|
        floor = FloorName.parse(display_name(floor_entity))
        next unless floor

        transformation = root_transform * floor_entity.transformation
        ScanCandidate.new(
          id: candidate_id(:structure, root, floor_entity),
          kind: :structure,
          entity: floor_entity,
          path: path_for([root, floor_entity]),
          floor: floor,
          target: ExportTarget.new(entity: floor_entity, transformation: transformation)
        )
      end
    end

    def rm_candidates(root, root_transform)
      container_children(root).filter_map do |floor_entity|
        floor = FloorName.parse(display_name(floor_entity))
        next unless floor

        floor_transform = root_transform * floor_entity.transformation
        zones = container_children(floor_entity).sort_by do |zone|
          [natural_sort_key(display_name(zone)), zone.persistent_id]
        end
        zone_targets = zones.map do |zone|
          ExportTarget.new(
            entity: zone,
            transformation: floor_transform * zone.transformation
          )
        end
        if zone_targets.empty?
          zone_targets << ExportTarget.new(entity: floor_entity, transformation: floor_transform)
        end

        ScanCandidate.new(
          id: candidate_id(:rm, root, floor_entity),
          kind: :rm,
          entity: floor_entity,
          path: path_for([root, floor_entity]),
          floor: floor,
          target: ExportTarget.new(entity: floor_entity, transformation: floor_transform),
          zone_targets: zone_targets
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

    def normalize_root_name(name)
      name.to_s.downcase.gsub(/[\s_\-]+/, '')
    end

    def path_for(entities)
      './' + entities.map { |entity| display_name(entity).empty? ? '(이름 없음)' : display_name(entity) }.join('/')
    end

    def candidate_id(kind, *instance_path)
      path_ids = instance_path.map(&:persistent_id).join(':')
      "#{kind}:#{path_ids}"
    end

    def natural_sort_key(value)
      value.to_s.downcase.gsub(/\d+/) { |digits| format('%010d', digits.to_i) }
    end
  end
end
