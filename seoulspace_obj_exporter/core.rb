# frozen_string_literal: true
# encoding: UTF-8

require 'sketchup.rb'

module SeoulSpaceObjExporter
  ROOT_PATH = __dir__ unless const_defined?(:ROOT_PATH, false)

  require_relative 'floor_name'
  require_relative 'name_rules'
  require_relative 'floor_name_settings'
  require_relative 'excluded_elements'
  require_relative 'group_aliases'
  require_relative 'scan_models'
  require_relative 'model_entity_query'
  require_relative 'model_scanner'
  require_relative 'scan_presenter'
  require_relative 'selection_resolver'
  require_relative 'export_plan'
  require_relative 'export_options'
  require_relative 'extension_settings'
  require_relative 'export_sessions'
  require_relative 'batch_exporter'
  require_relative 'ui/review_dialog'
  require_relative 'ui/export_progress_dialog'
  require_relative 'application_controller'
  require_relative 'ui_registration'

  APPLICATION = ApplicationController.new unless const_defined?(:APPLICATION, false)
  UI_REGISTRATION = UiRegistration.new(APPLICATION) unless const_defined?(:UI_REGISTRATION, false)
  UI_REGISTRATION.register
end
