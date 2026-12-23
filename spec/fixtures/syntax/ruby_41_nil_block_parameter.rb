# frozen_string_literal: true
# min_ruby: 4.1.0

class BlockRefuser
  def without_body(&nil)
  end

  def with_body(value, &nil)
    value.to_s
  end

  def self.singleton_without_body(&nil)
  end

  def self.singleton_with_body(name, key: 1, &nil)
    name + key.to_s
  end

  def keywords_then_no_block(first, second = 2, *rest, third:, **options, &nil)
    [first, second, rest, third, options]
  end

  def blocks_and_lambdas
    collect { |&nil| }
    collect { |item, &nil| item }
    collect do |item, &nil|
      item
    end
    empty = ->(&nil) {}
    pair = ->(left, right, &nil) do
      left + right
    end
    bare = -> value, &nil { value }
    [empty, pair, bare]
  end
end
