# stage.rb vendor:    copies the third-party xcframeworks named by products.yml `binaries` into
#                     build/vendor, where the framework targets that list them link them.
# stage.rb artifacts: completes build/artifacts, which holds our xcframeworks, with the
#                     third-party ones they need at runtime, as linked (allowlisted signatures
#                     removed) plus the required-reason APIs products.yml `privacy_apis` lists.
require_relative 'frameworkgen'
include FrameworkGen

# The resource bundles one of our frameworks carries in build/artifacts.
def bundles(framework)
  Dir.glob(File.join(ARTIFACTS, "#{framework}.xcframework/*/#{framework}.framework/*.bundle"))
end

def read_manifest(path)
  JSON.parse(capture!('plutil', '-convert', 'json', '-o', '-', path))
end

# The required-reason APIs a manifest declares: { category => reasons }.
def accessed_apis(manifest)
  manifest.fetch('NSPrivacyAccessedAPITypes', []).to_h do |api|
    [api.fetch('NSPrivacyAccessedAPIType'), api.fetch('NSPrivacyAccessedAPITypeReasons')]
  end
end

def merge_apis(*declarations)
  declarations.reduce({}) { |all, apis| all.merge(apis) { |_, ours, theirs| ours | theirs } }
end

# The APIs `privacy_apis` gives a framework: listed, or what its resource bundles declare.
def listed_apis(framework)
  entry = privacy_apis.fetch(framework)
  return entry.fetch('apis') unless entry.key?('bundles')

  manifests = Dir.glob(File.join(ARTIFACTS, entry['bundles'], 'PrivacyInfo.xcprivacy'))
  abort "#{framework}: no privacy manifests in #{entry['bundles']}" if manifests.empty?
  merge_apis(*manifests.map { |path| accessed_apis(read_manifest(path)) })
end

# Adds APIs to the privacy manifest at the root of a third-party framework's iOS slices, keeping
# what a manifest there already says. The simulator slice is then signed ad hoc, like ours: the
# simulator loads only signed code, and a build with signing off (as on CI) signs nothing.
def declare_apis(framework, apis)
  IOS_SLICES.each do |slice|
    bundle = File.join(ARTIFACTS, "#{framework}.xcframework", slice, "#{framework}.framework")
    path = File.join(bundle, 'PrivacyInfo.xcprivacy')
    manifest = File.exist?(path) ? read_manifest(path) : { 'NSPrivacyCollectedDataTypes' => [], 'NSPrivacyTracking' => false }
    declared = merge_apis(accessed_apis(manifest), apis)
    manifest['NSPrivacyAccessedAPITypes'] = declared.sort.map do |category, reasons|
      { 'NSPrivacyAccessedAPIType' => category, 'NSPrivacyAccessedAPITypeReasons' => reasons.sort }
    end
    File.write(path, JSON.generate(manifest))
    capture!('plutil', '-convert', 'xml1', path)
    capture!('codesign', '--force', '--sign', '-', bundle) if slice.end_with?('-simulator')
  end
end

case ARGV.first
when 'vendor'
  FileUtils.rm_rf(VENDOR)
  binaries = frameworks.flat_map { |name| framework(name).fetch('binaries', []) }.uniq
  binaries.each { |binary| copy_xcframework(third_party_xcframeworks.fetch(binary), VENDOR) }
when 'artifacts'
  missing = frameworks.reject { |framework| File.directory?(File.join(ARTIFACTS, "#{framework}.xcframework")) }
  abort "not built yet: #{missing.join(', ')} (run xcframework)" unless missing.empty?

  # React.xcframework is swapped in place between its Debug and Release builds by a React Native
  # script phase; the archive must have left the Release one there.
  last = Dir.glob(File.join(IOS, 'Pods/React-Core-prebuilt/.last_build_configuration')).first
  abort "React.xcframework is not the Release build (#{last && File.read(last).strip})" unless last && File.read(last).strip == 'Release'

  frameworks.map { |framework| dynamic_dependencies(framework) }.reduce(:merge).each do |name, source|
    copy_xcframework(source, ARTIFACTS) unless package_targets.key?(name)
  end

  # Debug symbols of the frameworks in `debug_symbol_strip` are removed. The simulator slice is
  # then signed ad hoc again, as in declare_apis.
  debug_symbol_strip.each do |framework|
    IOS_SLICES.each do |slice|
      bundle = File.join(ARTIFACTS, "#{framework}.xcframework", slice, "#{framework}.framework")
      capture!('strip', '-S', File.join(bundle, framework))
      capture!('codesign', '--force', '--sign', '-', bundle) if slice.end_with?('-simulator')
    end
  end

  # A framework copies the resource bundles of every pod it can see, so it repeats those of the
  # frameworks it builds on (React's privacy bundles): keep each in the framework that links it.
  frameworks.each do |framework|
    inherited = (closure(framework) - [framework]).flat_map { |dependency| bundles(dependency).map { |path| File.basename(path) } }
    bundles(framework).each { |bundle| FileUtils.rm_rf(bundle) if inherited.include?(File.basename(bundle)) }
  end

  privacy_apis.each_key { |framework| declare_apis(framework, listed_apis(framework)) }
  puts "staged: #{Dir.children(ARTIFACTS).sort.join(', ')}"
else
  abort 'usage: stage.rb vendor|artifacts'
end
