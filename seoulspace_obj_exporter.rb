# frozen_string_literal: true
# encoding: UTF-8

require 'sketchup.rb'
require 'extensions.rb'

module SeoulSpaceObjExporter
  EXTENSION_NAME = 'SeoulSpace_obj_Exporter'.freeze
  EXTENSION_VERSION = '0.1.0'.freeze

  EXTENSION = SketchupExtension.new(
    EXTENSION_NAME,
    File.join(__dir__, 'seoulspace_obj_exporter', 'core')
  )
  EXTENSION.creator = 'ULOL'
  EXTENSION.description = 'SeoulSpace 모델의 BoundingBox, 구조물, RM 구역을 OBJ 파일로 일괄 내보냅니다.'
  EXTENSION.version = EXTENSION_VERSION
  EXTENSION.copyright = 'Copyright 2026 ULOL. All rights reserved.'

  Sketchup.register_extension(EXTENSION, true)
end
