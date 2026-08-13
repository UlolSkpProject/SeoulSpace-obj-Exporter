# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class BatchExporter
    attr_reader :errors, :success_count

    def initialize(model:, plan:, progress:, export_options: ExportOptions.new,
                   excluded_elements: ExcludedElements.new)
      @model = model
      @plan = plan
      @progress = progress
      @export_options = export_options.exporter_options
      @excluded_elements = excluded_elements
      @index = 0
      @errors = []
      @success_count = 0
      @busy = false
      @cancel_requested = false
      @original_selection = []
      @original_active_path = nil
    end

    def busy?
      @busy
    end

    def cancel_requested?
      @cancel_requested
    end

    def cancel
      return false unless @busy

      @cancel_requested = true
      true
    end

    def start
      return false if @busy || @plan.empty?

      @busy = true
      @cancel_requested = false
      preserve_model_context
      @progress.begin_export(@plan)
      schedule_next
      true
    rescue StandardError => error
      errors << error_entry(nil, error)
      finish
      false
    end

    private

    def schedule_next
      ::UI.start_timer(0.01, false) { export_next }
    end

    def export_next
      return finish if cancel_requested? || @index >= @plan.jobs.length

      job = @plan.jobs[@index]
      begin
        @progress.job_running(@index, job)
        return finish if cancel_requested?

        export_job(job)
        if cancel_requested?
          @progress.job_cancelled(@index, job)
        else
          @success_count += 1
          @progress.job_complete(@index, job)
        end
      rescue StandardError => error
        errors << error_entry(job, error)
        begin
          @progress.job_failed(@index, job, error.message)
        rescue StandardError => progress_error
          puts "[SeoulSpaceObjExporter] Progress update failed: #{progress_error.class}: #{progress_error.message}"
        end
      end
      @index += 1
      cancel_requested? ? finish : schedule_next
    end

    def export_job(job)
      operation_started = false
      visibility_snapshot = { entities: {}, layers: {} }
      ensure_root_context
      validate_targets(job.targets)
      @model.start_operation('SeoulSpace OBJ 가시성 내보내기', true)
      operation_started = true

      isolate_targets(job.targets, visibility_snapshot)
      @model.selection.clear
      return if cancel_requested?

      @progress.job_exporting(@index, job)
      success = @model.export(job.path(@plan.directory), @export_options)
      raise "SketchUp OBJ Exporter가 #{job.filename} 내보내기에 실패했습니다." unless success
    ensure
      restore_visibility(visibility_snapshot)
      @model.abort_operation if operation_started
    end

    def validate_targets(targets)
      targets.each do |target|
        entity = target.entity
        raise '내보낼 그룹이 삭제되었거나 유효하지 않습니다.' unless entity && valid_entity?(entity)

        Array(target.instance_path).each do |ancestor|
          raise '내보낼 그룹 경로가 삭제되었거나 유효하지 않습니다.' unless valid_entity?(ancestor)
        end
      end
    end

    def isolate_targets(targets, snapshot)
      hide_entities(@model.entities, snapshot)

      isolation_parents(targets).each do |parent|
        nested = nested_entities(parent)
        hide_entities(nested, snapshot) if nested
      end

      targets.each do |target|
        target_path(target).each { |entity| make_visible(entity, snapshot) }
      end

      visited_definitions = {}
      targets.each do |target|
        hide_excluded_descendants(target.entity, snapshot, visited_definitions)
      end
    end

    def isolation_parents(targets)
      targets.flat_map do |target|
        path = target_path(target)
        path.length > 1 ? path[0...-1] : []
      end.uniq
    end

    def target_path(target)
      path = Array(target.instance_path)
      path.empty? ? [target.entity] : path
    end

    def hide_entities(entities, snapshot)
      entities.each { |entity| set_entity_hidden(entity, true, snapshot) }
    end

    def hide_excluded_descendants(entity, snapshot, visited_definitions)
      nested = nested_entities(entity)
      return unless nested

      key = nesting_key(entity)
      return if visited_definitions[key]

      visited_definitions[key] = true
      nested.each do |child|
        next unless nested_entities(child)

        if excluded_container?(child)
          set_entity_hidden(child, true, snapshot)
        else
          hide_excluded_descendants(child, snapshot, visited_definitions)
        end
      end
    end

    def make_visible(entity, snapshot)
      return unless valid_entity?(entity)

      set_entity_hidden(entity, false, snapshot)
      layer = entity.respond_to?(:layer) ? entity.layer : nil
      set_layer_visible(layer, true, snapshot) if layer
    end

    def set_entity_hidden(entity, hidden, snapshot)
      return unless valid_entity?(entity)
      return unless entity.respond_to?(:hidden?) && entity.respond_to?(:hidden=)

      snapshot[:entities][entity] = entity.hidden? unless snapshot[:entities].key?(entity)
      entity.hidden = hidden
    end

    def set_layer_visible(layer, visible, snapshot)
      return unless layer.respond_to?(:visible?) && layer.respond_to?(:visible=)

      snapshot[:layers][layer] = layer.visible? unless snapshot[:layers].key?(layer)
      layer.visible = visible
    end

    def restore_visibility(snapshot)
      snapshot[:entities].each do |entity, hidden|
        entity.hidden = hidden if valid_entity?(entity)
      rescue StandardError => error
        puts "[SeoulSpaceObjExporter] Entity visibility restore failed: #{error.class}: #{error.message}"
      end
      snapshot[:layers].each do |layer, visible|
        layer.visible = visible if layer.respond_to?(:visible=)
      rescue StandardError => error
        puts "[SeoulSpaceObjExporter] Tag visibility restore failed: #{error.class}: #{error.message}"
      end
    end

    def excluded_container?(entity)
      nested_entities(entity) && @excluded_elements.match?(display_name(entity))
    end

    def nested_entities(entity)
      return entity.entities if entity.respond_to?(:entities)
      return entity.definition.entities if entity.respond_to?(:definition)

      nil
    end

    def nesting_key(entity)
      nested_owner = entity.respond_to?(:definition) ? entity.definition : entity
      nested_owner.respond_to?(:persistent_id) ? nested_owner.persistent_id : nested_owner.object_id
    end

    def valid_entity?(entity)
      !entity.respond_to?(:valid?) || entity.valid?
    end

    def display_name(entity)
      name = entity.respond_to?(:name) ? entity.name.to_s.strip : ''
      return name unless name.empty?
      return entity.definition.name.to_s.strip if entity.respond_to?(:definition)

      ''
    end

    def preserve_model_context
      @original_selection = @model.selection.to_a
      @original_active_path = @model.active_path&.dup
      ensure_root_context
    end

    def ensure_root_context
      @model.active_path = nil if @model.active_path
    end

    def restore_model_context
      if @original_active_path && @original_active_path.all?(&:valid?)
        @model.active_path = @original_active_path
      end
      @model.selection.clear
      valid_selection = @original_selection.select(&:valid?)
      @model.selection.add(valid_selection) unless valid_selection.empty?
    rescue StandardError => error
      puts "[SeoulSpaceObjExporter] Model context restore failed: #{error.class}: #{error.message}"
    end

    def finish
      return unless @busy

      restore_model_context
      @busy = false
      @progress.finish(@plan, errors, success_count, cancelled: cancel_requested?)
    end

    def error_entry(job, error, filename: nil)
      {
        filename: filename || job&.filename || '(초기화)',
        message: "#{error.class}: #{error.message}"
      }
    end
  end
end
