# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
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

    def select(entities)
      ensure_root
      @model.selection.clear
      entities = Array(entities).compact
      @model.selection.add(entities) unless entities.empty?
    end

    def finish
      @model.active_path = @active_path if @active_path && @active_path.all?(&:valid?)
      @model.selection.clear
      valid_selection = @selection.select { |entity| !entity.respond_to?(:valid?) || entity.valid? }
      @model.selection.add(valid_selection) unless valid_selection.empty?
    rescue StandardError => error
      puts "[SeoulSpaceObjExporter] Model context restore failed: #{error.class}: #{error.message}"
    end
  end

  class ExcludedVisibilitySession
    def initialize(model, excluded_elements)
      @model = model
      @excluded_elements = excluded_elements
      @snapshot = {}
      @cache = {}
      @started = false
    end

    def start
      @model.start_operation('OBJ Helper 제외 요소 가시성', true)
      @started = true
    end

    def prepare(targets)
      clear
      Array(targets).each do |target|
        excluded_descendants(target.entity).each { |entity| hide(entity) }
      end
    end

    def clear
      @snapshot.each do |entity, hidden|
        entity.hidden = hidden if valid?(entity) && entity.respond_to?(:hidden=)
      end
      @snapshot.clear
    rescue StandardError => error
      puts "[SeoulSpaceObjExporter] Excluded visibility restore failed: #{error.class}: #{error.message}"
    end

    def finish
      clear
      @model.abort_operation if @started
      @started = false
    end

    private

    def excluded_descendants(entity, visiting = {})
      definition = definition_for(entity)
      return [] unless definition

      key = definition_key(definition)
      return @cache[key] if @cache.key?(key)
      return [] if visiting[key]

      visiting[key] = true
      result = child_containers(definition).flat_map do |child|
        if @excluded_elements.match?(display_name(child))
          [child]
        else
          excluded_descendants(child, visiting)
        end
      end
      @cache[key] = result.freeze
    ensure
      visiting.delete(key) if key
    end

    def child_containers(definition)
      definition.entities.select { |entity| !definition_for(entity).nil? }
    end

    def definition_for(entity)
      return entity.definition if entity.respond_to?(:definition) && entity.definition.respond_to?(:entities)
      return entity if entity.respond_to?(:entities)

      nil
    rescue StandardError
      nil
    end

    def definition_key(definition)
      definition.respond_to?(:persistent_id) ? definition.persistent_id : definition.object_id
    end

    def display_name(entity)
      name = entity.respond_to?(:name) ? entity.name.to_s.strip : ''
      return name unless name.empty?
      return entity.definition.name.to_s.strip if entity.respond_to?(:definition)

      ''
    end

    def hide(entity)
      return unless valid?(entity)
      return unless entity.respond_to?(:hidden?) && entity.respond_to?(:hidden=)

      @snapshot[entity] = entity.hidden? unless @snapshot.key?(entity)
      entity.hidden = true unless entity.hidden?
    end

    def valid?(entity)
      entity && (!entity.respond_to?(:valid?) || entity.valid?)
    end
  end

  class ObjExportAdapter
    def initialize(model, options)
      @model = model
      @options = options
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
        raise '내보낼 그룹이 삭제됐거나 유효하지 않습니다.' unless valid?(target.entity)

        Array(target.instance_path).each do |ancestor|
          raise '내보낼 그룹 경로가 삭제됐거나 유효하지 않습니다.' unless valid?(ancestor)
        end
      end
    end

    def valid?(entity)
      entity && (!entity.respond_to?(:valid?) || entity.valid?)
    end
  end
end
