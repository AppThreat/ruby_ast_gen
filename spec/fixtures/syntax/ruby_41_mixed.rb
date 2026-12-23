# frozen_string_literal: true
# min_ruby: 4.1.0

require "set"

module Mixed
  class Registry
    include Enumerable

    def initialize(entries = [], logger: nil, &block)
      @entries = entries
      @logger = logger
      instance_eval(&block) if block
    end

    def each(&)
      @entries.each(&)
    end

    def add(
      name,
      value,
      tags: [],
    )
      @entries << { name:, value:, tags: }
      self
    end

    def size(&nil)
      @entries.size
    end

    def self.build(*, **, &)
      new(*, **, &)
    end

    def names
      map { it[:name] }
    end

    def describe(entry, &nil)
      case entry
      in { name: String => name, tags: [*, :core, *] }
        "#{name} (core)"
      in { name: }
        name
      end
    end

    def matching?(name)
      name.start_with?("a")
        && name.length > 1
    end

    def pairs
      @entries.each_with_object({}) { |entry, result,| result[entry[:name]] = entry[:value] }
    end

    def validator
      ->(value, &nil) { !value.nil? }
    end
  end
end
