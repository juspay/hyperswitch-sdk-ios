# Zips every xcframework the products in products.yml ship into build/dist, each with its SPM
# checksum (SHA-256 of the zip), and writes build/dist/artifacts.json. Marks build/artifacts complete, which switches Package.swift
# to these local artifacts (see Package.swift).
require 'digest'
require_relative 'frameworkgen'
include FrameworkGen

FileUtils.rm_rf(DIST)
FileUtils.mkdir_p(DIST)
FileUtils.rm_f(File.join(ARTIFACTS, '.local'))

shipped =products.keys.flat_map { |product| product_contents(product) }.uniq - package_targets.keys
artifacts = shipped.sort.to_h do |name|
  xcframework = File.join(ARTIFACTS, "#{name}.xcframework")
  zip = File.join(DIST, "#{name}.xcframework.zip")
  run!('ditto', '-c', '-k', '--keepParent', xcframework, zip)
  [name, { 'checksum' => Digest::SHA256.file(zip).hexdigest }]
end

# The commit a checkout is at, with -dirty when it has uncommitted changes outside [excluded].
def source(dir, *excluded)
  sha = capture!('git', '-C', dir, 'rev-parse', 'HEAD').strip
  changes = capture!('git', '-C', dir, 'status', '--porcelain', '--ignore-submodules=all', '--', '.', *excluded.map { |path| ":!#{path}" })
  changes.strip.empty? ? sha : "#{sha}-dirty"
end

react_native = JSON.parse(File.read(File.join(IOS, '../node_modules/react-native/package.json'))).fetch('version')
File.write(File.join(DIST, 'artifacts.json'), JSON.pretty_generate(
  'version' => sdk_version,
  'reactNative' => react_native,
  'xcode' => capture!('xcodebuild', '-version').lines.first.strip,
  # What the artifacts were built from. Package.swift does not count: render rewrites it next.
  'sources' => {
    'hyperswitch-sdk-ios' => source(IOS, 'Package.swift'),
    'hyperswitch-client-core' => source(File.dirname(IOS)),
  },
  'artifacts' => artifacts,
) + "\n")
File.write(File.join(ARTIFACTS, '.local'), "Complete artifacts of #{sdk_version}; Package.swift uses them instead of the release.\n")
