# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'minitest/test_task'
require 'open3'
require 'rake'
require 'rubocop/rake_task'
require 'yard'
require 'yard/rake/yardoc_task'

RuboCop::RakeTask.new
YARD::Rake::YardocTask.new(:yard)

Minitest::TestTask.create(:test) do |task|
  task.libs << 'lib'
  task.libs << 'test'
  task.test_globs = ['test/**/*_test.rb']
  task.warning = true
end

# Verifies that YARD documentation coverage is 100%.
#
# @return [void]
# @raise [RuntimeError] When YARD fails or reports undocumented items.
def verify_yard_coverage!
  output, status = Open3.capture2e('bundle', 'exec', 'yard', 'stats', '--list-undoc', '--no-save')
  puts output
  raise 'yard stats failed' unless status.success?
  return if output.include?('100.00% documented')

  raise 'YARD documentation coverage is incomplete'
end

namespace :yard do
  desc 'Fail if YARD reports incomplete documentation coverage'
  task :verify do
    verify_yard_coverage!
  end
end

desc 'Run RuboCop, YARD coverage verification, and the full test suite'
task ci: %i[rubocop yard:verify test]

task default: :ci
