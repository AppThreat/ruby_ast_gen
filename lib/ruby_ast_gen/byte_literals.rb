# frozen_string_literal: true

module RubyAstGen
  # Accepts literals whose escapes are not valid UTF-8, such as "\xFE\xFF". Ruby accepts them, but
  # the `parser` gem's AST builder, which the prism grammars use too, reports them as errors, and
  # one error costs the whole file.
  module ByteLiterals
    # Prism's own errors for a regexp or a symbol whose escapes do not form characters of the encoding.
    ENCODING_ERROR = /\A(?:invalid multibyte escape|too short escaped multibyte character|invalid symbol\z)/

    # As Ruby reads it, which includes `# vim: set fileencoding=euc-jp`. The suffix is from Emacs.
    CODING_COMMENT = /\A(?:\xEF\xBB\xBF)?\s*#.*?coding\s*[:=]\s*([\w.-]+?)(?:-unix|-dos|-mac)?(?![\w.-])/in

    def self.accept_in(parser, buffer)
      parser.builder.extend(Strings)
      return unless declares_other_encoding?(buffer)

      parser.builder.extend(OtherEncoding)
      parser.extend(PrismErrors)
    end

    # The buffer holds the source as UTF-8 whatever its magic comment says, so the grammars check
    # regexps and symbols against UTF-8 also in a file where Ruby checks them against another encoding.
    def self.declares_other_encoding?(buffer)
      first, second = buffer.source.b.each_line.first(2)
      line = first&.start_with?("#!") ? second : first
      name = line.to_s[CODING_COMMENT, 1]
      !name.nil? && Encoding.find(name) != Encoding::UTF_8
    rescue ArgumentError
      # The comment names an encoding Ruby does not know.
      false
    end

    # For the builder of every file.
    module Strings
      private

      # The bytes go into the node as they are. The UTF-8 walk over the finished JSON replaces them
      # and sets `encoding_scrubbed`, and the node's `code` keeps the escapes as written.
      def string_value(token)
        token[0]
      end
    end

    # For the builder of a file in another encoding.
    module OtherEncoding
      private

      # The value may become a symbol, which Ruby creates from any bytes in a binary string but not
      # from invalid UTF-8.
      def string_value(token)
        value = super
        value.valid_encoding? ? value : value.b
      end

      # The builder compiles a regexp to find errors in it and its named captures. One that
      # compiles as bytes is well formed. Any other regexp keeps its original error.
      def static_regexp(parts, options)
        super
      rescue RegexpError
        regexp_of_bytes(parts, options) || raise
      end

      def regexp_of_bytes(parts, options)
        flags = Regexp::NOENCODING
        flags |= Regexp::EXTENDED if options.children.include?(:x)
        Regexp.new(static_string(parts).b, flags)
      rescue RegexpError
        nil
      end
    end

    # For the parser of a file in another encoding. Only prism's translation layer has this method.
    module PrismErrors
      private

      # The errors are removed, not skipped, because a result with any error gives no tree.
      def unwrap(result, ...)
        result.errors.reject! { |error| error.message.match?(ENCODING_ERROR) }
        super
      end
    end
  end
end
