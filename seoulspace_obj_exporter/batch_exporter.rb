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
      @visibility_snapshot = {}
      @applied_visibility = {}
      @visibility_operation_started = false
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
      begin_visibility_session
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
      ensure_root_context
      validate_targets(job.targets)
      apply_job_visibility(job.targets)
      @model.selection.clear
      return if cancel_requested?

      @progress.job_exporting(@index, job)
      success = @model.export(job.path(@plan.directory), @export_options)
      raise "SketchUp OBJ Exporter가 #{job.filename} 내보내기에 실패했습니다." unless success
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

    def apply_job_visibility(targets)
      overrides = desired_visibility(targets)
      previous = @applied_visibility
      @applied_visibility = overrides.dup
      (previous.keys | overrides.keys).each do |entity|
        next unless valid_entity?(entity)

        hidden = if overrides.key?(entity)
                   overrides[entity]
                 else
                   @visibility_snapshot.fetch(entity, entity.hidden?)
                 end
        set_container_hidden(entity, hidden)
      end
    end

    def desired_visibility(targets)
      overrides = {}
      root_containers.each { |entity| overrides[entity] = true }
      paths = targets.map { |target| target_path(target) }
      paths.each { |path| path.each { |entity| overrides[entity] = false } }

      allowed_children = Hash.new { |hash, parent| hash[parent] = {} }
      paths.each do |path|
        path.each_cons(2) { |parent, child| allowed_children[parent][child] = true }
      end
      allowed_children.each do |parent, allowed|
        container_children(parent).each do |child|
          overrides[child] = !allowed.key?(child)
        end
      end

      visited_definitions = {}
      targets.each do |target|
        collect_excluded_overrides(target.entity, overrides, visited_definitions)
      end
      overrides
    end

    def root_containers
      @model.entities.select { |entity| container?(entity) }
    end

    def target_path(target)
      path = Array(target.instance_path)
      path.empty? ? [target.entity] : path
    end

    def container_children(entity)
      nested = nested_entities(entity)
      nested ? nested.select { |child| container?(child) } : []
    end

    def collect_excluded_overrides(entity, overrides, visited_definitions)
      nested = nested_entities(entity)
      return unless nested

      key = nesting_key(entity)
      return if visited_definitions[key]

      visited_definitions[key] = true
      container_children(entity).each do |child|

        if excluded_container?(child)
          overrides[child] = true
        else
          collect_excluded_overrides(child, overrides, visited_definitions)
        end
      end
    end

    def set_container_hidden(entity, hidden)
      return unless valid_entity?(entity)
      return unless container?(entity)
      return unless entity.respond_to?(:hidden?) && entity.respond_to?(:hidden=)

      @visibility_snapshot[entity] = entity.hidden? unless @visibility_snapshot.key?(entity)
      return if entity.hidden? == hidden

      entity.hidden = hidden
    end

    def restore_visibility
      @visibility_snapshot.each do |entity, hidden|
        entity.hidden = hidden if valid_entity?(entity)
      rescue StandardError => error
        puts "[SeoulSpaceObjExporter] Entity visibility restore failed: #{error.class}: #{error.message}"
      end
      @visibility_snapshot.clear
      @applied_visibility.clear
    end

    def excluded_container?(entity)
      container?(entity) && @excluded_elements.match?(display_name(entity))
    end

    def container?(entity)
      entity.respond_to?(:hidden?) && !nested_entities(entity).nil?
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

    def begin_visibility_session
      @visibility_snapshot = {}
      @applied_visibility = {}
      @model.start_operation('SeoulSpace OBJ 배치 가시성', true)
      @visibility_operation_started = true
    end

    def end_visibility_session
      restore_visibility
      if @visibility_operation_started
        @model.abort_operation
        @visibility_operation_started = false
      end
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

      begin
        end_visibility_session
      rescue StandardError => error
        errors << error_entry(nil, error, filename: '(가시성 복원)')
      ensure
        restore_model_context
        @busy = false
        @progress.finish(@plan, errors, success_count, cancelled: cancel_requested?)
      end
    end

    def error_entry(job, error, filename: nil)
      {
        filename: filename || job&.filename || '(초기화)',
        message: "#{error.class}: #{error.message}"
      }
    end
  end
end
