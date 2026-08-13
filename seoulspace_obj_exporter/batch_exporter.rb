# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class BatchExporter
    EXPORT_OPTIONS = {
      units: 'model',
      triangulated_faces: true,
      doublesided_faces: false,
      edges: false,
      texture_maps: true,
      swap_yz: false,
      selectionset_only: true,
      show_summary: false
    }.freeze

    attr_reader :errors, :success_count

    def initialize(model:, plan:, progress:)
      @model = model
      @plan = plan
      @progress = progress
      @index = 0
      @errors = []
      @success_count = 0
      @busy = false
      @original_selection = []
      @original_active_path = nil
    end

    def busy?
      @busy
    end

    def start
      return false if @busy || @plan.empty?

      @busy = true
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
      return finish if @index >= @plan.jobs.length

      job = @plan.jobs[@index]
      begin
        @progress.job_running(@index, job)
        export_job(job)
        @success_count += 1
        @progress.job_complete(@index, job)
      rescue StandardError => error
        errors << error_entry(job, error)
        begin
          @progress.job_failed(@index, job, error.message)
        rescue StandardError => progress_error
          puts "[SeoulSpaceObjExporter] Progress update failed: #{progress_error.class}: #{progress_error.message}"
        end
      end
      @index += 1
      schedule_next
    end

    def export_job(job)
      operation_started = false
      @model.start_operation('SeoulSpace OBJ 임시 내보내기', true)
      operation_started = true

      staging_group = @model.entities.add_group
      staging_group.name = '__SeoulSpace_OBJ_Export__'
      job.targets.each { |target| add_target_instance(staging_group, target) }

      @model.selection.clear
      @model.selection.add(staging_group)
      success = @model.export(job.path(@plan.directory), EXPORT_OPTIONS)
      raise "SketchUp OBJ Exporter가 #{job.filename} 내보내기에 실패했습니다." unless success
    ensure
      @model.abort_operation if operation_started
    end

    def add_target_instance(staging_group, target)
      entity = target.entity
      raise '내보낼 그룹이 삭제되었거나 유효하지 않습니다.' unless entity&.valid?
      raise '내보낼 요소에 ComponentDefinition이 없습니다.' unless entity.respond_to?(:definition)

      instance = staging_group.entities.add_instance(entity.definition, target.transformation)
      instance.name = entity.name if entity.respond_to?(:name)
      instance.material = entity.material if entity.respond_to?(:material) && entity.material
      instance
    end

    def preserve_model_context
      @original_selection = @model.selection.to_a
      @original_active_path = @model.active_path&.dup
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
      @progress.finish(@plan, errors, success_count)
    end

    def error_entry(job, error)
      {
        filename: job&.filename || '(초기화)',
        message: "#{error.class}: #{error.message}"
      }
    end
  end
end
