# frozen_string_literal: true

module SeoulSpaceObjExporter
  class SelectionResolver
    def initialize(scan_result)
      @scan_result = scan_result
    end

    def resolve(raw_ids)
      checked = Array(raw_ids).map(&:to_s).to_h { |id| [id, true] }
      resolved = []
      frontier_ids = []
      root_summaries = {}

      @scan_result.candidates.each do |candidate|
        next if candidate.excluded

        if checked[candidate.id]
          resolved << whole_candidate(candidate)
          frontier_ids << candidate.id
          root_summaries[candidate.id] = selected_item_count(candidate)
          next
        end

        nodes = selected_frontier(candidate.nodes, checked)
        next if nodes.empty?

        targets = nodes.map(&:target)
        resolved << partial_candidate(candidate, targets)
        frontier_ids.concat(nodes.map(&:id))
        root_summaries[candidate.id] = selected_direct_count(candidate.nodes, checked)
      end

      SelectionResolution.new(
        candidates: resolved,
        frontier_ids: frontier_ids,
        root_summaries: root_summaries
      )
    end

    private

    def whole_candidate(candidate)
      ResolvedCandidate.new(
        candidate,
        export_targets: candidate.export_targets,
        zone_targets: candidate.zone_targets
      )
    end

    def partial_candidate(candidate, targets)
      ResolvedCandidate.new(
        candidate,
        export_targets: candidate.kind == :rm ? candidate.export_targets : targets,
        zone_targets: candidate.kind == :rm ? targets : candidate.zone_targets
      )
    end

    def selected_frontier(nodes, checked)
      nodes.flat_map do |node|
        if node.excluded
          []
        elsif checked[node.id]
          [node]
        else
          selected_frontier(node.children, checked)
        end
      end
    end

    def selected_direct_count(nodes, checked)
      nodes.count { |node| !selected_frontier([node], checked).empty? }
    end

    def selected_item_count(candidate)
      candidate.nodes.empty? ? 1 : candidate.nodes.length
    end
  end
end
