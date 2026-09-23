# frozen_string_literal: true
# encoding: UTF-8

require 'digest'
require 'fileutils'
require 'pathname'

module SeoulSpaceObjExporter
  class TexturePostProcessor
    Result = Struct.new(:reference_count, :unique_texture_count, :removed_source_count, keyword_init: true)

    MAP_DIRECTIVE = /\A(\s*(?:map_Ka|map_Kd|map_Ks|map_Ns|map_d|bump|map_bump|disp|decal|refl)\s+)(.*?)(\r?\n)?\z/i.freeze

    def initialize(directory, texture_directory_name: 'textures')
      @directory = File.expand_path(directory)
      @texture_directory = File.join(@directory, texture_directory_name)
      @digest_cache = {}
      @digest_destinations = {}
    end

    def process(mtl_paths: nil)
      paths = normalized_mtl_paths(mtl_paths)
      return empty_result if paths.empty?

      index_existing_textures
      rewrites = {}
      removable_sources = {}
      reference_count = 0
      used_digests = {}

      paths.each do |mtl_path|
        content = File.read(mtl_path, encoding: Encoding::UTF_8)
        rewritten = content.lines.map do |line|
          replacement, source = rewrite_line(line, mtl_path)
          if source
            reference_count += 1
            used_digests[replacement[:digest]] = true
            removable_sources[source] = true unless same_path?(source, replacement[:destination])
            replacement[:line]
          else
            line
          end
        end.join
        rewrites[mtl_path] = rewritten if rewritten != content
      end

      commit_rewrites(rewrites)
      removed = remove_sources(removable_sources.keys)

      Result.new(
        reference_count: reference_count,
        unique_texture_count: used_digests.length,
        removed_source_count: removed
      )
    end

    private

    def empty_result
      Result.new(reference_count: 0, unique_texture_count: 0, removed_source_count: 0)
    end

    def normalized_mtl_paths(paths)
      list = paths ? Array(paths) : glob_files(@directory, '*.mtl')
      list.map { |path| File.expand_path(path) }
          .select { |path| File.file?(path) && within_export_directory?(path) }
          .uniq
          .sort
    end

    def rewrite_line(line, mtl_path)
      match = MAP_DIRECTIVE.match(line)
      return [nil, nil] unless match

      parsed = resolve_reference(match[2], File.dirname(mtl_path))
      return [nil, nil] unless parsed

      source = parsed[:source]
      return [nil, nil] unless within_export_directory?(source)

      digest = digest_for(source)
      destination = destination_for(source, digest)
      relative = Pathname.new(destination).relative_path_from(Pathname.new(File.dirname(mtl_path))).to_s.tr('\\', '/')
      rendered_path = quote_path_if_needed(relative)
      options = parsed[:prefix]
      body = options.empty? ? rendered_path : "#{options} #{rendered_path}"
      newline = match[3].to_s

      [{ line: "#{match[1]}#{body}#{newline}", destination: destination, digest: digest }, source]
    end

    def resolve_reference(raw_reference, base_directory)
      value = raw_reference.to_s.strip
      return nil if value.empty?

      quoted = value.match(/\A(.*?)(["'])(.+)\2\z/)
      if quoted
        source = expand_reference(quoted[3], base_directory)
        return { source: source, prefix: quoted[1].strip } if File.file?(source)
      end

      candidate_offsets(value).each do |offset|
        candidate = value[offset..].to_s.strip
        source = expand_reference(unquote(candidate), base_directory)
        next unless File.file?(source)

        return { source: source, prefix: value[0...offset].to_s.strip }
      end
      nil
    end

    def candidate_offsets(value)
      offsets = [0]
      value.to_enum(:scan, /\s+/).each { offsets << Regexp.last_match.end(0) }
      offsets.uniq
    end

    def unquote(value)
      return value[1...-1] if value.length >= 2 && ((value.start_with?('"') && value.end_with?('"')) ||
                                                        (value.start_with?("'") && value.end_with?("'")))

      value
    end

    def expand_reference(reference, base_directory)
      normalized = reference.tr('\\', File::SEPARATOR)
      File.expand_path(normalized, base_directory)
    end

    def index_existing_textures
      return unless Dir.exist?(@texture_directory)

      glob_files(@texture_directory, '*').sort.each do |path|
        next unless File.file?(path)

        @digest_destinations[digest_for(path)] ||= path
      end
    end

    def destination_for(source, digest)
      existing = @digest_destinations[digest]
      return existing if existing

      FileUtils.mkdir_p(@texture_directory)
      destination = available_destination(File.basename(source), digest)
      FileUtils.cp(source, destination) unless same_path?(source, destination)
      @digest_destinations[digest] = destination
    end

    def available_destination(basename, digest)
      candidate = File.join(@texture_directory, basename)
      return candidate unless File.exist?(candidate)
      return candidate if File.file?(candidate) && digest_for(candidate) == digest

      extension = File.extname(basename)
      stem = File.basename(basename, extension)
      suffix_length = 8
      loop do
        candidate = File.join(@texture_directory, "#{stem}_#{digest[0, suffix_length]}#{extension}")
        return candidate unless File.exist?(candidate)
        return candidate if File.file?(candidate) && digest_for(candidate) == digest

        suffix_length += 4
      end
    end

    def digest_for(path)
      expanded = File.expand_path(path)
      @digest_cache[expanded] ||= Digest::SHA256.file(expanded).hexdigest
    end

    def quote_path_if_needed(path)
      path.match?(/\s/) ? "\"#{path.gsub('"', '\\"')}\"" : path
    end

    def commit_rewrites(rewrites)
      return if rewrites.empty?

      token = "#{Process.pid}-#{object_id}"
      temps = {}
      backups = {}
      committed = []

      begin
        rewrites.each do |path, content|
          temp = "#{path}.seoulspace-#{token}.tmp"
          File.write(temp, content, mode: 'wb')
          temps[path] = temp
        end

        rewrites.each_key do |path|
          backup = "#{path}.seoulspace-#{token}.bak"
          File.rename(path, backup)
          backups[path] = backup
          File.rename(temps.fetch(path), path)
          committed << path
        end
      rescue StandardError
        committed.reverse_each do |path|
          File.delete(path) if File.exist?(path)
          File.rename(backups[path], path) if backups[path] && File.exist?(backups[path])
        end
        backups.each do |path, backup|
          File.rename(backup, path) if !File.exist?(path) && File.exist?(backup)
        end
        raise
      ensure
        temps.each_value { |temp| File.delete(temp) if File.exist?(temp) }
        backups.each_value { |backup| File.delete(backup) if File.exist?(backup) }
      end
    end

    def remove_sources(paths)
      removed = 0
      paths.uniq.each do |path|
        next unless File.file?(path)
        next unless within_export_directory?(path)
        next if within_texture_directory?(path)

        File.delete(path)
        removed += 1
        remove_empty_parents(File.dirname(path))
      end
      removed
    end

    def remove_empty_parents(directory)
      current = File.expand_path(directory)
      while within_export_directory?(current) && !same_path?(current, @directory) &&
            !same_path?(current, @texture_directory) && Dir.exist?(current) && Dir.empty?(current)
        Dir.rmdir(current)
        current = File.dirname(current)
      end
    end

    def within_export_directory?(path)
      within_directory?(path, @directory)
    end

    def within_texture_directory?(path)
      within_directory?(path, @texture_directory)
    end

    def within_directory?(path, directory)
      candidate = File.expand_path(path).tr('\\', '/').downcase
      root = File.expand_path(directory).tr('\\', '/').downcase
      candidate == root || candidate.start_with?("#{root}/")
    end

    def same_path?(left, right)
      File.expand_path(left).tr('\\', '/').casecmp?(File.expand_path(right).tr('\\', '/'))
    end

    def glob_files(directory, pattern)
      Dir.glob(pattern, base: directory).map { |name| File.join(directory, name) }
    end
  end
end
