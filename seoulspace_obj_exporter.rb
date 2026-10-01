# frozen_string_literal: true
# encoding: UTF-8

require 'sketchup.rb'
require 'extensions.rb'

module SeoulSpaceObjExporter
  set_constant = lambda do |name, value|
    remove_const(name) if const_defined?(name, false)
    const_set(name, value)
  end

  set_constant.call(:EXTENSION_NAME, 'OBJ Exporter'.freeze)
  set_constant.call(:EXTENSION_VERSION, '1.0.4'.freeze)
  set_constant.call(:EXTENSION_CREATOR, 'ULOL'.freeze)
  set_constant.call(:EXTENSION_DESCRIPTION, 'Bounding Box, Modeling, RM 구역을 OBJ 파일 내보내기 도구'.freeze)
  set_constant.call(:EXTENSION_COPYRIGHT, 'Copyright 2026 ULOL. All rights reserved.'.freeze)
  set_constant.call(
    :EXTENSION,
    SketchupExtension.new(
      EXTENSION_NAME,
      File.join(__dir__, 'seoulspace_obj_exporter', 'core')
    )
  )
  EXTENSION.creator = EXTENSION_CREATOR
  EXTENSION.description = EXTENSION_DESCRIPTION
  EXTENSION.version = EXTENSION_VERSION
  EXTENSION.copyright = EXTENSION_COPYRIGHT

  Sketchup.register_extension(EXTENSION, true)
end
