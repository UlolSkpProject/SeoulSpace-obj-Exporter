# frozen_string_literal: true

module SeoulSpaceObjExporter
  class ScanPresenter
    def initialize(scan_result, query)
      @scan_result = scan_result
      @query = query
    end

    def payload
      grouped = @scan_result.candidates.group_by(&:kind)
      bounding_boxes = Array(grouped[:bounding_box])
      structures = floor_sorted(grouped[:structure])
      rm_floors = floor_sorted(grouped[:rm])
      {
        bounding_boxes: bounding_boxes.map { |candidate| candidate_payload(candidate) },
        structures: structures.map { |candidate| candidate_payload(candidate) },
        rm_floors: rm_floors.map { |candidate| candidate_payload(candidate) },
        summary: {
          bounding_box_count: bounding_boxes.length,
          structure_count: structures.length,
          rm_floor_count: rm_floors.length,
          rm_zone_count: rm_floors.sum { |candidate| candidate.zone_targets.length }
        }
      }
    end

    private

    def candidate_payload(candidate)
      payload = entity_payload(candidate.entity).merge(
        id: candidate.id,
        kind: candidate.kind.to_s,
        path: candidate.path,
        visible: candidate.visible,
        excluded: candidate.excluded,
        item_count: candidate.nodes.empty? ? 1 : candidate.nodes.length,
        children: candidate.nodes.map { |node| node_payload(node) }
      )
      payload[:floor] = candidate.floor.to_h if candidate.floor
      if candidate.kind == :rm
        payload[:zone_count] = candidate.zone_targets.length
        payload[:single_zone_fallback] = candidate.single_zone_fallback
      end
      payload
    end

    def node_payload(node)
      entity_payload(node.entity).merge(
        id: node.id,
        path: node.path,
        visible: node.visible,
        excluded: node.excluded,
        children: node.children.map { |child| node_payload(child) }
      )
    end

    def entity_payload(entity)
      {
        name: @query.display_name(entity, fallback: '(이름 없음)'),
        entity_type: @query.entity_type(entity),
        solid: @query.solid?(entity)
      }
    end

    def floor_sorted(items)
      Array(items).sort_by { |candidate| candidate.floor.sort_key + [candidate.path.downcase] }
    end
  end
end
