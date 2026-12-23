# frozen_string_literal: true
# min_ruby: 4.1.0

class TrailingCommas
  def positional(
    first,
    second,
  )
    first + second
  end

  def optional(first, second = 2,)
    first + second
  end

  def splat(first, *rest,)
    [first, rest]
  end

  def keywords(
    name:,
    count: 1,
  )
    name * count
  end

  def keyword_splat(name:, **options,)
    [name, options]
  end

  def no_keywords(value, **nil,)
    value
  end

  def self.singleton(first, second,)
    [first, second]
  end

  def without_body(first,
                   second,
  )
  end

  def block_signatures
    collect { |key, value,| key }
    collect do |first, second,|
      second
    end
  end
end
