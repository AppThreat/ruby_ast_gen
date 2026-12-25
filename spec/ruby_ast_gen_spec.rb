# frozen_string_literal: true

require "tempfile"

RSpec.describe RubyAstGen do
  temp_name = ""
  let(:temp_file) do
    file = Tempfile.new("test_ruby_code")
    temp_name = File.basename(file.path)
    file
  end

  after(:each) do
    temp_file.close
    temp_file.unlink
  end

  def code(s)
    temp_file.write(s)
    temp_file.rewind
  end

  def expect_no_unhandled_node_warning
    expect(RubyAstGen::Logger).not_to receive(:warn).with(/Unhandled AST node type/)
  end

  it "should parse a class successfully" do
    code(<<~CODE)
      class Foo
        CONST = 1
      end
    CODE
    ast = RubyAstGen.parse_file(temp_file.path, temp_name)
    expect(ast).not_to be_nil
  end

  it "should parse assignment to HEREDOCs successfully" do
    code(<<~CODE)
      multi_line_string = <<-TEXT
      This is a multi-line string.
      You can freely write across
      multiple lines using heredoc.
      TEXT
    CODE
    ast = RubyAstGen.parse_file(temp_file.path, temp_name)
    expect(ast).not_to be_nil
  end

  it "should parse call with HEREDOC args successfully" do
    code(<<~CODE)
      puts(<<-ARG1, <<-ARG2)
      This is the first HEREDOC.
      It spans multiple lines.
      ARG1
      This is the second HEREDOC.
      It also spans multiple lines.
      ARG2
    CODE
    ast = RubyAstGen.parse_file(temp_file.path, temp_name)
    expect(ast).not_to be_nil
  end

  it "should create a singleton object body successfully" do
    code(<<~CODE)
      class C
       class << self
        def f(x)
         x + 1
        end
       end
      end
    CODE
    ast = RubyAstGen.parse_file(temp_file.path, temp_name)
    expect(ast).not_to be_nil
  end

  it "should create an operator assignment successfully" do
    code(<<~CODE)
      def foo(x)
        x += 1
      end
    CODE
    ast = RubyAstGen.parse_file(temp_file.path, temp_name)
    expect(ast).not_to be_nil
  end

  it "should create a function with a keyword option argument sucessfully" do
    code(<<~CODE)
      def foo(a, bar: "default")
        puts(bar)
      end
    CODE
    ast = RubyAstGen.parse_file(temp_file.path, temp_name)
    expect(ast).not_to be_nil
  end

  it "should parse a large code snippet sucessfully" do
    code(<<~CODE)
      # frozen_string_literal: true
      Railsgoat::Application.routes.draw do

        get "login" => "sessions#new"
        get "signup" => "users#new"
        get "logout" => "sessions#destroy"

        get "forgot_password" => "password_resets#forgot_password"
        post "forgot_password" => "password_resets#send_forgot_password"
        get "password_resets" => "password_resets#confirm_token"
        post "password_resets" => "password_resets#reset_password"

        get "dashboard/doc" => "dashboard#doc"

        resources :sessions

        resources :users do
          get "account_settings"

          resources :retirement
          resources :paid_time_off
          resources :work_info
          resources :performance
          resources :benefit_forms
          resources :messages

          resources :pay do
            collection do
              post "update_dd_info"
              post "decrypted_bank_acct_num"
            end
          end

        end

        get "download" => "benefit_forms#download"
        post "upload" => "benefit_forms#upload"

        resources :tutorials do
          collection do
            get "credentials"
          end
        end

        resources :schedule do
          collection do
            get "get_pto_schedule"
          end
        end

        resources :admin do
          get "dashboard"
          get "get_user"
          post "delete_user"
          patch "update_user"
          get "get_all_users"
          get "analytics"
        end

        resources :dashboard do
          collection do
            get "home"
            get "change_graph"
          end
        end

        namespace :api, defaults: {format: "json"} do
          namespace :v1 do
            resources :users
            resources :mobile
          end
        end

        root to: "sessions#new"
      end
    CODE
    ast = RubyAstGen.parse_file(temp_file.path, temp_name)
    expect(ast).not_to be_nil
  end

  context "Literals" do
    it "parses bare true and false" do
        code(<<~RUBY)
        a = true
        b = false
        RUBY
        ast = RubyAstGen.parse_file(temp_file.path, temp_name)
        expect(ast).not_to be_nil
    end

    it "parses boolean literals in an array" do
        code("[true, false, nil]")
        ast = RubyAstGen.parse_file(temp_file.path, temp_name)
        expect(ast).not_to be_nil
    end

    it "parses complex and rational literals" do
      code(<<~RUBY)
        c = 42i
        r = 3.14r
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end
  end

  context "Pattern Matching Extensions" do
    it "parses constant patterns (const_pattern)" do
      code(<<~RUBY)
        val = 1
        case val
        in Integer
          :int
        in String
          :str
        end
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses variable capture in array patterns (match_write)" do
      code(<<~RUBY)
        case [1, 2]
        in [a, b]
          a + b
        end
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses find patterns" do
      code(<<~RUBY)
        case [1, 2, 3]
        in [*, 2, *]
          :found
        end
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses pinned array patterns" do
        code(<<~RUBY)
            x = 10
            case [x, 2, 3]
            in [^x, y, z]
            :matched
            end
        RUBY
        ast = RubyAstGen.parse_file(temp_file.path, temp_name)
        expect(ast).not_to be_nil
    end

    it "parses pinned hash patterns" do
        code(<<~RUBY)
            x = :foo
            case {a: x, b: 2}
            in {a: ^x, b: y}
            :ok
            end
        RUBY
        ast = RubyAstGen.parse_file(temp_file.path, temp_name)
        expect(ast).not_to be_nil
    end
  end

  context "Ruby 3.4 syntax", if: (Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.4")) do
    it "parses default block parameter in do/end blocks" do
      code(<<~RUBY)
        [10, 20, 30].select do
          it > 15
        end
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses nested `it` blocks correctly" do
      code(<<~RUBY)
        [1, 2, 3].map { it * 2 }.each { puts it }
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses simple method call with **nil keyword splat" do
      code(<<~RUBY)
        send_email(to: "hello@appthreat.com", **nil)
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses a method definition using **nil as default keyword args" do
      code(<<~RUBY)
        def configure(**nil)
          opts
        end
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses a chain mixing `it` and **nil" do
      code(<<~RUBY)
        [4,5,6].reject { it.even? }.map { process(it, **nil) }
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses the new default block parameter `it`" do
      code(<<~RUBY)
        result = [1, 2, 3].map { it * 2 }
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses keyword splatting of `nil` (`**nil` → `{}`)" do
      code(<<~RUBY)
        def handle_options(**opts); opts; end
        handle_options(**nil)
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "raises on block‐arg in index assignment (syntax removed in 3.4)" do
       code(<<~RUBY)
         numbers = []
         even_block = ->(x) { x.even? }
         numbers[&even_block] = 10
       RUBY
       ast = RubyAstGen.parse_file(temp_file.path, temp_name)
       expect(ast).to be_nil
     end

     it "raises on keyword‐arg in index assignment (syntax removed in 3.4)" do
       code(<<~RUBY)
         class Matrix
           def []=(*args, **kwargs); end
         end
         matrix = Matrix.new
         matrix[5, axis: :y] = 8
       RUBY
       ast = RubyAstGen.parse_file(temp_file.path, temp_name)
       expect(ast).to be_nil
     end
  end

  context "Ruby 4.0 syntax", if: (Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("4.0.0")) do
    it "parses leading && operator (multiline chain)" do
      code(<<~RUBY)
        def valid?
          condition1
          && condition2
        end
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses leading || operator (multiline chain)" do
      code(<<~RUBY)
        result = part1
          || part2
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses leading `and` operator" do
      code(<<~RUBY)
        x = true
        y = false
        res = x
          and y
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "parses *nil splat syntax" do
      code(<<~RUBY)
        def foo(*args)
          args
        end
        foo(*nil)
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end
  end

  context "Modern and edge syntax coverage" do
    it "handles anonymous rest, keyword-rest, and block forwarding explicitly", if: (Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.2")) do
      code(<<~RUBY)
        def wrapper(*, **, &)
          target(*, **, &)
        end
      RUBY

      expect_no_unhandled_node_warning
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)

      expect(ast).not_to be_nil
      expect(ast[:body][:arguments].first[:type]).to eq("forwarded_restarg")
      expect(ast[:body][:arguments][1][:children].first[:type]).to eq("forwarded_kwrestarg")
      expect(ast[:body][:arguments][2][:type]).to eq("block_pass")
    end

    it "parses a broad corpus of current Ruby syntax without generic node warnings", if: (Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("4.0.0")) do
      code(<<~RUBY)
        x = 1
        guard = true
        value = {a: x, b: [x, 2, 3]}

        result = case value
                 in {a:, b: [^x, *rest], **nil} if guard
                   rest
                 in [*, 1, *] => found
                   found
                 else
                   nil
                 end

        range_values = [..10, 1.., ...10, 1...]
        lambda_value = ->(item, scale = 2, *rest, flag:, **kw, &blk) { item * scale }
        transformed = [1, 2, 3].map { _1 + 1 }.select { it > 2 }
        rightward = transformed => captured
        maybe = object&.call(**nil)
        args = [*nil]
        regexp = /\#{x}\n/imx
      RUBY

      expect_no_unhandled_node_warning
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)

      expect(ast).not_to be_nil
    end

    it "serializes parser edge node types with stable semantic keys" do
      RubyAstGen.parser_for_current_ruby
      send_node = Parser::AST::Node.new(:send, [nil, :receiver])
      int_node = Parser::AST::Node.new(:int, [1])
      value_node = Parser::AST::Node.new(:str, ["value"])
      nodes = [
        Parser::AST::Node.new(:index, [send_node, int_node]),
        Parser::AST::Node.new(:indexasgn, [send_node, int_node, value_node]),
        Parser::AST::Node.new(:arg_expr, [send_node]),
        Parser::AST::Node.new(:restarg_expr, [send_node]),
        Parser::AST::Node.new(:blockarg_expr, [send_node]),
        Parser::AST::Node.new(:objc_kwarg, [:label, :name]),
        Parser::AST::Node.new(:numargs, [2]),
        Parser::AST::Node.new(:empty_else, []),
        Parser::AST::Node.new(:lambda, []),
        Parser::AST::Node.new(:kwargs, [Parser::AST::Node.new(:hash, [])]),
        Parser::AST::Node.new(:blocknilarg, []),
        Parser::AST::Node.new(:itblock, [send_node, :it, int_node])
      ]

      expect_no_unhandled_node_warning
      json_nodes = nodes.map { |node| NodeHandling.ast_to_json(node, "", file_path: temp_name) }

      expect(json_nodes.map { |node| node[:type] }).to include("index", "indexasgn", "objc_kwarg", "empty_else", "lambda", "kwargs", "blocknilarg", "itblock")
      expect(json_nodes[0][:receiver][:type]).to eq("send")
      expect(json_nodes[1][:value][:type]).to eq("str")
      expect(json_nodes[5][:key]).to eq(:label)
      expect(json_nodes[7]).not_to have_key(:children)
      expect(json_nodes[8]).not_to have_key(:children)
      expect(json_nodes[9][:children].first[:type]).to eq("hash")
      expect(json_nodes[10]).to include(value: nil)
      expect(json_nodes[11][:param]).to eq(:it)
      expect(json_nodes[11][:call]).to include(type: "send", name: :receiver)
      expect(json_nodes[11][:body]).to include(type: "int", value: 1)
    end
  end

  context "Parser target decoupling" do
    it "prefers a Prism translation parser by default", if: SpecCapabilities::PRISM do
      parser = RubyAstGen.parser_for_current_ruby(log: false)
      expect(parser.to_s).to eq(RubyAstGen.newest_prism_translation_parser.to_s)
      expect(parser.to_s).to match(/\APrism::Translation::Parser\d+\z/)
    end

    it "selects the exact grammar requested via parser_target", if: SpecCapabilities::PRISM do
      parser = RubyAstGen.parser_for_current_ruby(log: false, parser_target: "3.4")
      expect(parser.to_s).to eq("Prism::Translation::Parser34")
    end

    it "falls back to the parser gem grammar for versions prism does not translate" do
      parser = RubyAstGen.parser_for_current_ruby(log: false, parser_target: "2.7")
      expect(parser.to_s).to eq("Parser::Ruby27")
    end

    it "treats a missing minor version as .0" do
      expect(RubyAstGen.version_pair("4")).to eq([4, 0])
      expect(RubyAstGen.parser_for_current_ruby(log: false, parser_target: "3").to_s).to eq("Parser::Ruby30")
    end

    it "falls back to the newest grammar for a target no grammar provides", if: SpecCapabilities::PRISM do
      parser = RubyAstGen.parser_for_current_ruby(log: false, parser_target: "9.9")
      expect(parser).to eq(RubyAstGen.newest_prism_translation_parser)
    end

    it "parses Ruby 4.0 leading operators with the newest-grammar default", if: SpecCapabilities::PRISM do
      code(<<~RUBY)
        x = a
          && b
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
    end

    it "retries with the newest grammar when the selected target rejects the syntax", if: SpecCapabilities::PRISM do
      code(<<~RUBY)
        x = a
          && b
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name, parser_target: "3.3")
      expect(ast).not_to be_nil
      expect(ast[:parser_backend]).to eq(RubyAstGen.newest_prism_translation_parser.to_s)
    end

    it "retries with the two newest grammars, never the one that failed", if: SpecCapabilities::PRISM do
      newest = RubyAstGen.newest_prism_translation_parser
      previous = RubyAstGen.syntax_retry_parsers(newest).first

      expect(RubyAstGen.syntax_retry_parsers(newest)).to eq([previous])
      expect(RubyAstGen.syntax_retry_parsers(previous)).to eq([newest])
      expect(RubyAstGen.syntax_retry_parsers(nil)).to eq([newest, previous])
    end

    it "still rejects files no grammar can parse" do
      code("def foo(")
      expect(RubyAstGen.parse_file(temp_file.path, temp_name)).to be_nil
    end

    it "accepts --parser-target from the CLI", if: SpecCapabilities::PRISM do
      require "tmpdir"
      require "open3"
      require "rbconfig"
      exe = File.expand_path("../exe/ruby_ast_gen", __dir__)
      source_file = Tempfile.new(["parser_target", ".rb"])
      out_dir = Dir.mktmpdir
      begin
        source_file.write("x = a\n  && b\n")
        source_file.rewind
        _stdout, _stderr, status = Open3.capture3(RbConfig.ruby, exe, "-i", source_file.path, "-o", out_dir, "-e", "ZZZNOMATCH", "--parser-target", "4.0")
        expect(status).to be_success
        expect(File).to exist(File.join(out_dir, "#{File.basename(source_file.path)}.json"))
      ensure
        source_file.close
        source_file.unlink
        FileUtils.remove_entry(out_dir) rescue nil
      end
    end

    it "raises for an invalid parser_target instead of exiting" do
      # Exiting is the CLI's job (see exe/ruby_ast_gen); the library raises so an embedded
      # caller does not lose its process over one bad option.
      expect { RubyAstGen.validated_parser_target("banana") }
        .to raise_error(ArgumentError, /Invalid --parser-target 'banana'/)
    end

    it "exits with an error for an invalid --parser-target" do
      require "tmpdir"
      require "open3"
      require "rbconfig"
      exe = File.expand_path("../exe/ruby_ast_gen", __dir__)
      source_file = Tempfile.new(["parser_target", ".rb"])
      out_dir = Dir.mktmpdir
      begin
        source_file.write("x = 1")
        source_file.rewind
        stdout, stderr, status = Open3.capture3(RbConfig.ruby, exe, "-i", source_file.path, "-o", out_dir, "--parser-target", "banana")
        expect(status).not_to be_success
        expect(stdout + stderr).to include("Invalid --parser-target")
      ensure
        source_file.close
        source_file.unlink
        FileUtils.remove_entry(out_dir) rescue nil
      end
    end
  end
  
  context "Specific Prism Bug Reports" do
    it "parses character literals with control escape sequences correctly" do
      code("x = ?\\C-\\]") 
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
      
      expect(ast[:type]).to eq("lvasgn")
      
      rhs = ast[:rhs]
      expect(rhs[:type]).to eq("str")
      expect(rhs[:value]).to eq("\u001D")
    end

    it "parses heredocs inside procs correctly" do
      code(<<~RUBY)
        f = proc { <<END }
          heredoc_content
        END
      RUBY
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
      
      block_node = ast[:rhs]
      expect(block_node[:type]).to eq("block")
      
      body_node = block_node[:body]
      expect(body_node[:type]).to eq("str")
      expect(body_node[:value]).to include("heredoc_content")
    end

    it "parses top-level constant operator assignment (::Foo ||= ...)" do
      code("::Foo ||= p(1)")
      ast = RubyAstGen.parse_file(temp_file.path, temp_name)
      expect(ast).not_to be_nil
      
      expect(ast[:type]).to eq("or_asgn")
      
      lhs = ast[:lhs]
      expect(lhs[:type]).to eq("casgn")
      
      expect(lhs[:base][:type]).to eq("cbase")
      expect(lhs[:lhs]).to eq(:Foo)
      
      rhs = ast[:rhs]
      expect(rhs[:type]).to eq("send")
      expect(rhs[:name]).to eq(:p)
    end
  end
end
