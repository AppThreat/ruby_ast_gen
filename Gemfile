# frozen_string_literal: true

source "https://rubygems.org"

gemspec

gem "ostruct", "~> 0.6.3"
gem "parser", "~> 3.3.14.0"
# 2.2 is the first prism whose parser translation handles `&nil` on a method
# with a body; 2.0 and 2.1 raise NoMethodError there.
gem "prism", "~> 2.2"

# Development only. The group is load-bearing beyond bundler: the gems outside
# it are exactly what the SEA builds vendor, and spec/sea_bundle_spec.rb reads
# this file to hold the build scripts' embedded copies to that set.
group :development do
  gem "rake", "~> 13.4.2"
  gem "rspec", "~> 3.13.2"
end
