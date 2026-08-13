# frozen_string_literal: true

require 'minitest/autorun'

require_relative '../seoulspace_obj_exporter/ui/export_progress_dialog'

class ExportProgressDialogTest < Minitest::Test
  FakeDialog = Struct.new(:sizes) do
    def set_size(width, height)
      sizes << [width, height]
    end
  end

  def test_content_height_includes_title_bar_and_is_clamped
    progress = SeoulSpaceObjExporter::UI::ExportProgressDialog.new(Object.new)
    fake_dialog = FakeDialog.new([])
    progress.instance_variable_set(:@dialog, fake_dialog)

    progress.send(:resize_to_content, 300, 42)
    progress.send(:resize_to_content, 100, 30)
    progress.send(:resize_to_content, 600, 45)

    assert_equal [430, 342], fake_dialog.sizes[0]
    assert_equal [430, 280], fake_dialog.sizes[1]
    assert_equal [430, 520], fake_dialog.sizes[2]
  end
end
