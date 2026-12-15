#!/usr/bin/env ruby
# Idempotently wires RegistrationKit and the registration files into EarTranslator.xcodeproj.
require 'xcodeproj'

root = File.expand_path('..', __dir__)
project = Xcodeproj::Project.open(File.join(root, 'EarTranslator.xcodeproj'))
target = project.targets.find { |t| t.name == 'EarTranslator' } or abort 'target not found'
group = project.main_group['EarTranslator'] or abort 'group not found'

# Local package reference
unless project.root_object.package_references.any? { |r| r.isa == 'XCLocalSwiftPackageReference' && r.relative_path == 'RegistrationKit' }
  ref = project.new(Xcodeproj::Project::Object::XCLocalSwiftPackageReference)
  ref.relative_path = 'RegistrationKit'
  project.root_object.package_references << ref
end

# Product dependency + link
unless target.package_product_dependencies.any? { |d| d.product_name == 'RegistrationKit' }
  dep = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  dep.product_name = 'RegistrationKit'
  target.package_product_dependencies << dep
  bf = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  bf.product_ref = dep
  target.frameworks_build_phase.files << bf
end

def add_source(target, group, name)
  ref = group.files.find { |f| f.path == name } || group.new_file(name)
  target.source_build_phase.add_file_reference(ref, true) unless target.source_build_phase.files_references.include?(ref)
end

add_source(target, group, 'AppConfig.swift')
group.new_reference('EarTranslator.entitlements') unless group.files.any? { |f| f.path == 'EarTranslator.entitlements' }

sub = group['Registration'] || group.new_group('Registration', 'Registration')
%w[RegistrationView.swift AccountSection.swift].each { |n| add_source(target, sub, n) }

# Remove PasswordGateView
project.files.select { |f| f.path == 'PasswordGateView.swift' }.each do |f|
  target.source_build_phase.files.select { |b| b.file_ref == f }.each(&:remove_from_project)
  f.remove_from_project
end

target.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'EarTranslator/EarTranslator.entitlements'
end

project.save
