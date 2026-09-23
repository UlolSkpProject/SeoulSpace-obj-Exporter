# frozen_string_literal: true
# encoding: UTF-8

require 'sketchup.rb'
require 'extensions.rb'

module SeoulSpaceObjExporter
  EXTENSION_NAME = 'SeoulSpace OBJ Exporter'.freeze
  EXTENSION_VERSION = '1.0.4'.freeze
  EXTENSION_CREATOR = 'ULOL'.freeze
  EXTENSION_DESCRIPTION = 'SeoulSpace 모델의 Bounding Box, Modeling, RM 구역을 OBJ 파일로 일괄 내보냅니다.'.freeze
  EXTENSION_COPYRIGHT = 'Copyright 2026 ULOL. All rights reserved.'.freeze

  EXTENSION = SketchupExtension.new(
    EXTENSION_NAME,
    File.join(__dir__, 'seoulspace_obj_exporter', 'core')
  )
  EXTENSION.creator = EXTENSION_CREATOR
  EXTENSION.description = EXTENSION_DESCRIPTION
  EXTENSION.version = EXTENSION_VERSION
  EXTENSION.copyright = EXTENSION_COPYRIGHT

  Sketchup.register_extension(EXTENSION, true)
end
