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
      @visibility = VisibilitySession.new(model)
      @adapter = ObjExportAdapter.new(model, export_options.exporter_options)
      @visibility_plans = VisibilityPlanner.new(
        model: model, jobs: plan.jobs, excluded_elements: excluded_elements
      ).build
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
      @visibility.start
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
      @context.ensure_root
      @visibility.apply(@visibility_plans.fetch(@index))
      @context.clear_selection
      return if cancel_requested?

      @progress.job_exporting(@index, job)
      @adapter.export(job, @plan.directory)
    end

    def notify_failure(job, error)
      @progress.job_failed(@index, job, error.message)
    rescue StandardError => progress_error
      puts "[SeoulSpaceObjExporter] Progress update failed: #{progress_error.class}: #{progress_error.message}"
    end

    def finish
      return unless @busy

      begin
        @visibility.finish
      rescue StandardError => error
        errors << error_entry(nil, error, filename: '(가시성 복원)')
      ensure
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
