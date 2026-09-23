# frozen_string_literal: true
# encoding: UTF-8

module SeoulSpaceObjExporter
  class ModelEntityQuery
    def initialize(model)
      @model = model
    end

    def root_containers
      @model.entities.select { |entity| container?(entity) }
    end

    def root_groups
      @model.entities.select { |entity| entity.is_a?(Sketchup::Group) }
    end

    def top_level_group?(entity)
      entity.is_a?(Sketchup::Group) && @model.entities.to_a.include?(entity)
    end

    def container_children(entity)
      child_entities(entity).select { |child| container?(child) }
    end

    def child_entities(entity)
      return entity.entities if entity.respond_to?(:entities)
      return entity.definition.entities if entity.respond_to?(:definition)

      []
    end

    def container?(entity)
      entity.is_a?(Sketchup::Group) || entity.is_a?(Sketchup::ComponentInstance)
    end

    def display_name(entity, fallback: '')
      name = entity.respond_to?(:name) ? entity.name.to_s.strip : ''
      return name unless name.empty?

      definition_name = entity.respond_to?(:definition) ? entity.definition.name.to_s.strip : ''
      definition_name.empty? ? fallback : definition_name
    end

    def path_for(entities)
      entities.map { |entity| display_name(entity, fallback: '(이름 없음)') }.join('/')
    end

    def entity_type(entity)
      entity.is_a?(Sketchup::Group) ? 'Group' : 'Component'
    end

    def solid?(entity)
      return entity.definition.manifold? == true if entity.respond_to?(:definition) && entity.definition.respond_to?(:manifold?)

      entity.respond_to?(:manifold?) && entity.manifold? == true
    rescue StandardError
      false
    end

    def visible?(entity)
      return false if entity.respond_to?(:hidden?) && entity.hidden?

      layer = entity.respond_to?(:layer) ? entity.layer : nil
      return false if layer && layer.respond_to?(:visible?) && !layer.visible?

      true
    rescue StandardError
      true
    end

    def persistent_id(entity)
      entity.persistent_id
    end

    def natural_sort_key(value)
      value.to_s.downcase.gsub(/\d+/) { |digits| format('%010d', digits.to_i) }
    end
  end
end
