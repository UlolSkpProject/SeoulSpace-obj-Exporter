# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class ExportEntityQuery
    def initialize(model)
      @model = model
    end

    def roots
      @model.entities.select { |entity| container?(entity) }
    end

    def children(entity)
      nested = nested_entities(entity)
      nested ? nested.select { |child| container?(child) } : []
    end

    def container?(entity)
      entity.respond_to?(:hidden?) && !nested_entities(entity).nil?
    end

    def valid?(entity)
      entity && (!entity.respond_to?(:valid?) || entity.valid?)
    end

    def display_name(entity)
      name = entity.respond_to?(:name) ? entity.name.to_s.strip : ''
      return name unless name.empty?
      return entity.definition.name.to_s.strip if entity.respond_to?(:definition)

      ''
    end

    def definition_key(entity)
      owner = entity.respond_to?(:definition) ? entity.definition : entity
      owner.respond_to?(:persistent_id) ? owner.persistent_id : owner.object_id
    end

    private

    def nested_entities(entity)
      return entity.entities if entity.respond_to?(:entities)
      return entity.definition.entities if entity.respond_to?(:definition)

      nil
    end
  end

  class VisibilityPlanner
    def initialize(model:, jobs:, excluded_elements:, query: nil)
      @jobs = jobs
      @excluded_elements = excluded_elements
      @query = query || ExportEntityQuery.new(model)
      @roots = @query.roots.freeze
      @children_cache = {}
      @excluded_descendants_cache = {}
    end

    def build
      @jobs.map { |job| plan_for(job.targets) }.freeze
    end

    private

    def plan_for(targets)
      overrides = @roots.to_h { |entity| [entity, true] }
      paths = targets.map { |target| target_path(target) }
      paths.each { |path| path.each { |entity| overrides[entity] = false } }

      allowed_children = Hash.new { |hash, parent| hash[parent] = {} }
      paths.each { |path| path.each_cons(2) { |parent, child| allowed_children[parent][child] = true } }
      allowed_children.each do |parent, allowed|
        children(parent).each { |child| overrides[child] = !allowed.key?(child) }
      end

      targets.each do |target|
        excluded_descendants(target.entity).each { |entity| overrides[entity] = true }
      end
      overrides.freeze
    end

    def target_path(target)
      path = Array(target.instance_path)
      path.empty? ? [target.entity] : path
    end

    def children(entity)
      @children_cache[entity] ||= @query.children(entity).freeze
    end

    def excluded_descendants(entity, visiting = {})
      key = @query.definition_key(entity)
      return @excluded_descendants_cache[key] if @excluded_descendants_cache.key?(key)
      return [] if visiting[key]

      visiting[key] = true
      result = children(entity).flat_map do |child|
        if @excluded_elements.match?(@query.display_name(child))
          [child]
        else
          excluded_descendants(child, visiting)
        end
      end
      visiting.delete(key)
      @excluded_descendants_cache[key] = result.freeze
    end
  end

  class VisibilitySession
    def initialize(model, query: nil)
      @model = model
      @query = query || ExportEntityQuery.new(model)
      @snapshot = {}
      @applied = {}
      @started = false
    end

    def start
      @model.start_operation('OBJ Helper 배치 가시성', true)
      @started = true
    end

    def apply(overrides)
      previous = @applied
      @applied = overrides
      (previous.keys | overrides.keys).each do |entity|
        next unless @query.valid?(entity)

        hidden = overrides.key?(entity) ? overrides[entity] : @snapshot.fetch(entity, entity.hidden?)
        set_hidden(entity, hidden)
      end
    end

    def finish
      restore
      @model.abort_operation if @started
      @started = false
    end

    def restore
      @snapshot.each { |entity, hidden| entity.hidden = hidden if @query.valid?(entity) }
      @snapshot.clear
      @applied = {}
    rescue StandardError => error
      puts "[SeoulSpaceObjExporter] Entity visibility restore failed: #{error.class}: #{error.message}"
    end

    private

    def set_hidden(entity, hidden)
      return unless @query.container?(entity)
      return unless entity.respond_to?(:hidden?) && entity.respond_to?(:hidden=)

      @snapshot[entity] = entity.hidden? unless @snapshot.key?(entity)
      entity.hidden = hidden unless entity.hidden? == hidden
    end
  end

  class ModelContextSession
    def initialize(model)
      @model = model
      @selection = []
      @active_path = nil
    end

    def start
      @selection = @model.selection.to_a
      @active_path = @model.active_path&.dup
      ensure_root
    end

    def ensure_root
      @model.active_path = nil if @model.active_path
    end

    def clear_selection
      @model.selection.clear
    end

    def finish
      @model.active_path = @active_path if @active_path && @active_path.all?(&:valid?)
      @model.selection.clear
      valid_selection = @selection.select(&:valid?)
      @model.selection.add(valid_selection) unless valid_selection.empty?
    rescue StandardError => error
      puts "[SeoulSpaceObjExporter] Model context restore failed: #{error.class}: #{error.message}"
    end
  end

  class ObjExportAdapter
    def initialize(model, options, query: nil)
      @model = model
      @options = options
      @query = query || ExportEntityQuery.new(model)
    end

    def export(job, directory)
      validate_targets(job.targets)
      success = @model.export(job.path(directory), @options)
      raise "SketchUp OBJ Exporter가 #{job.filename} 내보내기에 실패했습니다." unless success

      true
    end

    private

    def validate_targets(targets)
      targets.each do |target|
        raise '내보낼 그룹이 삭제됐거나 유효하지 않습니다.' unless @query.valid?(target.entity)

        Array(target.instance_path).each do |ancestor|
          raise '내보낼 그룹 경로가 삭제됐거나 유효하지 않습니다.' unless @query.valid?(ancestor)
        end
      end
    end
  end
end
