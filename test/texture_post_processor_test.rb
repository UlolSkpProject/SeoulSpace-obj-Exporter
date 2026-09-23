# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'

require_relative '../seoulspace_obj_exporter/texture_post_processor'

class TexturePostProcessorTest < Minitest::Test
  def test_deduplicates_identical_textures_and_rewrites_mtl_paths
    Dir.mktmpdir do |directory|
      first_dir = File.join(directory, '1F')
      second_dir = File.join(directory, '2F')
      FileUtils.mkdir_p(first_dir)
      FileUtils.mkdir_p(second_dir)

      File.binwrite(File.join(first_dir, 'Wall.png'), 'same-image')
      File.binwrite(File.join(second_dir, 'Wall_1.png'), 'same-image')
      first_mtl = File.join(directory, '1F.mtl')
      second_mtl = File.join(directory, '2F.mtl')
      File.write(first_mtl, "newmtl Wall\nmap_Kd 1F/Wall.png\n")
      File.write(second_mtl, "newmtl Wall\nmap_Kd 2F/Wall_1.png\n")

      result = SeoulSpaceObjExporter::TexturePostProcessor.new(directory).process

      assert_equal 2, result.reference_count
      assert_equal 1, result.unique_texture_count
      assert_equal 2, result.removed_source_count
      assert File.file?(File.join(directory, 'textures', 'Wall.png'))
      assert_includes File.read(first_mtl), 'map_Kd textures/Wall.png'
      assert_includes File.read(second_mtl), 'map_Kd textures/Wall.png'
      refute File.exist?(first_dir)
      refute File.exist?(second_dir)
    end
  end

  def test_keeps_same_named_textures_with_different_contents
    Dir.mktmpdir do |directory|
      first_dir = File.join(directory, '1F')
      second_dir = File.join(directory, '2F')
      FileUtils.mkdir_p(first_dir)
      FileUtils.mkdir_p(second_dir)

      File.binwrite(File.join(first_dir, 'Wall.png'), 'image-a')
      File.binwrite(File.join(second_dir, 'Wall.png'), 'image-b')
      first_mtl = File.join(directory, '1F.mtl')
      second_mtl = File.join(directory, '2F.mtl')
      File.write(first_mtl, "map_Kd 1F/Wall.png\n")
      File.write(second_mtl, "map_Kd 2F/Wall.png\n")

      result = SeoulSpaceObjExporter::TexturePostProcessor.new(directory).process

      textures = Dir.glob(File.join(directory, 'textures', 'Wall*.png')).map { |path| File.basename(path) }
      assert_equal 2, result.unique_texture_count
      assert_equal 2, textures.length
      assert_includes textures, 'Wall.png'
      assert textures.any? { |name| name.match?(/\AWall_[0-9a-f]{8,}\.png\z/) }

      first_ref = File.read(first_mtl)[/map_Kd\s+(.+)$/, 1]
      second_ref = File.read(second_mtl)[/map_Kd\s+(.+)$/, 1]
      refute_equal first_ref, second_ref
      assert first_ref.start_with?('textures/')
      assert second_ref.start_with?('textures/')
    end
  end

  def test_preserves_texture_map_options_and_quotes_paths_with_spaces
    Dir.mktmpdir do |directory|
      source_dir = File.join(directory, '1F')
      FileUtils.mkdir_p(source_dir)
      File.binwrite(File.join(source_dir, 'Wall Texture.png'), 'image')
      mtl = File.join(directory, '1F.mtl')
      File.write(mtl, "map_Kd -s 1 1 1 \"1F/Wall Texture.png\"\n")

      SeoulSpaceObjExporter::TexturePostProcessor.new(directory).process

      assert_includes File.read(mtl), 'map_Kd -s 1 1 1 "textures/Wall Texture.png"'
    end
  end

  def test_only_processes_explicit_mtl_paths_when_supplied
    Dir.mktmpdir do |directory|
      FileUtils.mkdir_p(File.join(directory, '1F'))
      FileUtils.mkdir_p(File.join(directory, '2F'))
      File.binwrite(File.join(directory, '1F', 'Wall.png'), 'one')
      File.binwrite(File.join(directory, '2F', 'Wall.png'), 'two')
      first_mtl = File.join(directory, '1F.mtl')
      second_mtl = File.join(directory, '2F.mtl')
      File.write(first_mtl, "map_Kd 1F/Wall.png\n")
      File.write(second_mtl, "map_Kd 2F/Wall.png\n")

      SeoulSpaceObjExporter::TexturePostProcessor.new(directory).process(mtl_paths: [first_mtl])

      assert_includes File.read(first_mtl), 'map_Kd textures/Wall.png'
      assert_includes File.read(second_mtl), 'map_Kd 2F/Wall.png'
      assert File.file?(File.join(directory, '2F', 'Wall.png'))
    end
  end
end
