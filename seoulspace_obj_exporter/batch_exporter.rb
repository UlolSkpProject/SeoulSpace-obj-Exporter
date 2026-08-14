# frozen_string_literal: true
# encoding: UTF-8

require_relative 'export_sessions'

module SeoulSpaceObjExporter
  class BatchExporter
    attr_reader :errors, :success_count

    def initialize(model:, plan:, progress:, export_options: ExportOptions.new,
                   excluded_elements: ExcludedElements.new, timer: nil)
      @model = model
      @plan = plan
      @progress = progress
      @timer = timer || ->(&block) { ::UI.start_timer(0.01, false, &block) }
      @index = 0
      @errors = []
      @success_count = 0
      @busy = false
      @cancel_requested = false
      @context = ModelContextSession.new(model)
      @excluded_visibility = ExcludedVisibilitySession.new(model, excluded_elements)
      @adapter = ObjExportAdapter.new(model, export_options.exporter_options)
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
      @context.start
      @excluded_visibility.start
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
      @timer.call { export_next }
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
        notify_failure(job, error)
      end
      @index += 1
      cancel_requested? ? finish : schedule_next
    end

    def export_job(job)
      @excluded_visibility.prepare(job.targets)
      select_targets_in_parent_context(job.targets)
      return if cancel_requested?

      @progress.job_exporting(@index, job)
      @adapter.export(job, @plan.directory)
    ensure
      @excluded_visibility.clear
    end

    def select_targets_in_parent_context(targets)
      targets = Array(targets)
      raise '내보낼 대상이 없습니다.' if targets.empty?

      parent_paths = targets.map { |target| Array(target.instance_path)[0...-1] }
      parent_path = parent_paths.first
      unless parent_paths.all? { |path| path == parent_path }
        raise '하나의 OBJ에 포함될 대상들의 부모 ActivePath가 서로 다릅니다.'
      end

      @model.selection.clear
      @model.active_path = parent_path.empty? ? nil : parent_path
      @model.selection.add(targets.map(&:entity))
    end

    def notify_failure(job, error)
      @progress.job_failed(@index, job, error.message)
    rescue StandardError => progress_error
      puts "[SeoulSpaceObjExporter] Progress update failed: #{progress_error.class}: #{progress_error.message}"
    end

    def finish
      return unless @busy

      begin
        @excluded_visibility.finish
      rescue StandardError => error
        errors << error_entry(nil, error, filename: '(제외 요소 가시성 복원)')
      ensure
        @context.ensure_root
        @context.finish
        @busy = false
        @progress.finish(@plan, errors, success_count, cancelled: cancel_requested?)
      end
    end

    def error_entry(job, error, filename: nil)
      { filename: filename || job&.filename || '(초기화)', message: "#{error.class}: #{error.message}" }
    end
  end
end
