# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  ExportJob = Struct.new(:stage, :filename, :targets, keyword_init: true) do
    def path(directory)
      File.join(directory, filename)
    end

    def to_h(index)
      {
        index: index,
        stage: stage.to_s,
        filename: filename,
        target_count: targets.length
      }
    end
  end

  class ExportPlan
    attr_reader :directory, :jobs

    def self.build(scan_result, selected_ids, directory)
      new(directory, build_jobs(scan_result.selected(selected_ids)))
    end

    def self.build_jobs(candidates)
      jobs = []
      jobs.concat(bounding_box_jobs(candidates))
      jobs.concat(structure_jobs(candidates))
      jobs.concat(rm_jobs(candidates))
      jobs
    end

    def self.bounding_box_jobs(candidates)
      selected = candidates.select { |candidate| candidate.kind == :bounding_box }
      return [] if selected.empty?

      [ExportJob.new(
        stage: :bounding_box,
        filename: 'BB.obj',
        targets: selected.flat_map(&:export_targets)
      )]
    end

    def self.structure_jobs(candidates)
      selected = candidates.select { |candidate| candidate.kind == :structure }
      selected.group_by { |candidate| candidate.floor.key }
              .values
              .sort_by { |group| group.first.floor.sort_key }
              .map do |group|
        floor = group.first.floor
        ExportJob.new(
          stage: :structure,
          filename: "#{floor.output_prefix}.obj",
          targets: group.flat_map(&:export_targets)
        )
      end
    end

    def self.rm_jobs(candidates)
      selected = candidates.select { |candidate| candidate.kind == :rm }
      selected.group_by { |candidate| candidate.floor.key }
              .values
              .sort_by { |group| group.first.floor.sort_key }
              .flat_map do |group|
        floor = group.first.floor
        targets = group.sort_by { |candidate| [candidate.path.downcase, candidate.id] }.flat_map(&:zone_targets)
        targets.each_with_index.map do |target, index|
          ExportJob.new(
            stage: :rm,
            filename: "#{floor.output_prefix}_R#{index + 1}.obj",
            targets: [target]
          )
        end
      end
    end

    private_class_method :build_jobs, :bounding_box_jobs, :structure_jobs, :rm_jobs

    def initialize(directory, jobs)
      @directory = File.expand_path(directory)
      @jobs = jobs
    end

    def empty?
      jobs.empty?
    end

    def existing_paths
      jobs.map { |job| job.path(directory) }.select { |path| File.exist?(path) }
    end

    def payload
      {
        directory: directory,
        jobs: jobs.each_with_index.map { |job, index| job.to_h(index) },
        total: jobs.length
      }
    end
  end
end
