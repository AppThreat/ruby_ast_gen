# frozen_string_literal: true

source "https://rubygems.org"

gemspec

gem "ostruct", "~> 0.6.3"
gem "parser", "~> 3.3.14.0"
# The floor must stay above 2.1: prism 2.0 and 2.1 raise NoMethodError on a
# method that has both a `&nil` parameter and a body.
gem "prism", "~> 2.3"

# Development only. The group is load-bearing beyond bundler: the gems outside
# it are exactly what the SEA builds vendor, and spec/sea_bundle_spec.rb reads
# this file to hold the build scripts' embedded copies to that set.
group :development do
  gem "rake", "~> 13.4.2"
  gem "rspec", "~> 3.13.2"
end
