require 'digest'
require 'tmpdir'
require_relative 'lib/frameworkgen'
include FrameworkGen

VERSION = sdk_version
TAG = "v#{VERSION}"
MANIFEST = File.join(IOS, 'Package.swift')
REPOSITORY = File.read(MANIFEST)[%r{^let repository = "https://github\.com/([^"]+)"$}, 1] or
             abort 'Package.swift has no `let repository = "https://github.com/<owner>/<name>"`'

def artifacts
  @artifacts ||= begin
    path = File.join(DIST, 'artifacts.json')
    abort 'build/dist is empty: run frameworkgen/build.sh all' unless File.exist?(path)
    JSON.parse(File.read(path))
  end
end

# Every zip's checksum, by artifact name.
def checksums
  artifacts.fetch('artifacts').transform_values { |info| info.fetch('checksum') }
end

# build/dist holds this version, unchanged since it was packaged, and Package.swift lists
# exactly its zips and checksums.
def check_dist!
  built = artifacts.fetch('version')
  abort "build/dist holds #{built}, Version.swift says #{VERSION}: run frameworkgen/build.sh all" unless built == VERSION
  text = File.read(MANIFEST)
  listed = text.scan(/^\s*\("(\w+)", "(\h{64})"\),$/).to_h
  unless text.include?(%(let version = "#{VERSION}")) && listed == checksums
    abort 'Package.swift does not list build/dist: run frameworkgen/build.sh render'
  end
  checksums.each do |name, checksum|
    zip = File.join(DIST, "#{name}.xcframework.zip")
    next if File.exist?(zip) && Digest::SHA256.file(zip).hexdigest == checksum

    abort "#{File.basename(zip)} is not the one packaged: run frameworkgen/build.sh all"
  end
end

# This version's release (draft or published), or nil.
def release
  JSON.parse(capture!('gh', 'api', "repos/#{REPOSITORY}/releases?per_page=100")).find do |candidate|
    candidate['tag_name'] == TAG
  end
end

def notes
  sources = artifacts.fetch('sources').map { |repository, commit| "juspay/#{repository}@#{commit}" }
  <<~MD
    ```swift
    .package(url: "https://github.com/#{REPOSITORY}", from: "#{VERSION}")
    ```

    Built from #{sources.join(' and ')} with #{artifacts.fetch('xcode')} and React Native #{artifacts.fetch('reactNative')}.
  MD
end

# The release's assets are build/dist's zips and artifacts.json, byte for byte.
def check_assets!(current)
  assets = current.fetch('assets').to_h { |asset| [asset.fetch('name'), asset.fetch('id')] }
  expected = checksums.keys.map { |name| "#{name}.xcframework.zip" } + ['artifacts.json']
  unless assets.keys.sort == expected.sort
    abort "#{TAG}'s assets are not build/dist's: missing #{expected - assets.keys}, extra #{assets.keys - expected}"
  end
  Dir.mktmpdir do |dir|
    checksums.each do |name, checksum|
      zip = "#{name}.xcframework.zip"
      path = File.join(dir, zip)
      system('gh', 'api', '-H', 'Accept: application/octet-stream', "repos/#{REPOSITORY}/releases/assets/#{assets.fetch(zip)}", out: path) or
        abort "could not download #{zip} from #{TAG}"
      abort "#{zip} on GitHub is not build/dist's" unless Digest::SHA256.file(path).hexdigest == checksum
    end
  end
  puts "#{TAG}: all #{checksums.size} zips on GitHub match build/dist"
end

def stage(clone)
  abort 'usage: release.rb stage <clone of the package repository>' unless clone
  abort "#{clone} is not a git clone" unless File.directory?(File.join(clone, '.git'))
  origin = capture!('git', '-C', clone, 'remote', 'get-url', 'origin').strip
  abort "#{clone} is a clone of #{origin}, not #{REPOSITORY}" unless origin.match?(%r{github\.com[:/]#{Regexp.escape(REPOSITORY)}(\.git)?\z})
  check_dist!
  unless capture!('git', '-C', clone, 'ls-remote', '--tags', 'origin', "refs/tags/#{TAG}").strip.empty?
    abort "#{REPOSITORY} has #{TAG} already: a published version is final, release a new one"
  end

  FileUtils.cp(MANIFEST, clone)
  FileUtils.cp(File.join(IOS, 'LICENSE'), clone)
  FileUtils.rm_rf(File.join(clone, 'Sources'))
  FileUtils.cp_r(File.join(IOS, 'Sources'), clone)
  # The README's merchant sections: everything before Development.
  readme = File.read(File.join(IOS, 'README.md')).split(/^## Development$/).first
  File.write(File.join(clone, 'README.md'), "#{readme.rstrip}\n")
  puts capture!('git', '-C', clone, 'status', '--short')
  puts "staged #{VERSION} in #{clone}: commit it there, then run `release.rb draft`"
end

def draft(allow_dirty)
  check_dist!
  dirty = artifacts.fetch('sources').select { |_, commit| commit.end_with?('-dirty') }.keys
  unless dirty.empty? || allow_dirty
    abort "build/dist was built with uncommitted changes in #{dirty.join(' and ')}: commit them and " \
          'run frameworkgen/build.sh all again (or pass --allow-dirty)'
  end
  if (existing = release)
    hint = existing['draft'] ? " (a draft: `gh release delete #{TAG} --repo #{REPOSITORY}` to start over)" : ''
    abort "#{REPOSITORY} has a #{TAG} release already#{hint}"
  end

  notes_file = File.join(DIST, 'release-notes.md')
  File.write(notes_file, notes)
  zips = checksums.keys.map { |name| File.join(DIST, "#{name}.xcframework.zip") }
  run!('gh', 'release', 'create', TAG, '--repo', REPOSITORY, '--draft', '--title', TAG,
       '--notes-file', notes_file, *zips, File.join(DIST, 'artifacts.json'))
  check_assets!(release)
  puts "next: tag the staged commit #{TAG}, push it and the tag, then run `release.rb publish`"
end

def publish
  check_dist!
  current = release
  abort "#{REPOSITORY} has no #{TAG} release: run `release.rb draft`" unless current
  abort "#{TAG} is published already" unless current['draft']
  tagged = capture!('gh', 'api', "repos/#{REPOSITORY}/contents/Package.swift?ref=#{TAG}", '--jq', '.content').unpack1('m')
  abort "the #{TAG} tag's Package.swift is not this build's: stage, commit and tag again" unless tagged == File.read(MANIFEST)
  check_assets!(current)
  run!('gh', 'release', 'edit', TAG, '--repo', REPOSITORY, '--draft=false', '--latest')
  resolve
end

# Resolving downloads every binary artifact and checks it against the checksum in the tag's
# Package.swift, as a merchant's Xcode does.
def resolve
  identity = REPOSITORY.split('/').last.downcase
  dependencies = products.keys.map { |product| %(.product(name: "#{product}", package: "#{identity}")) }
  Dir.mktmpdir do |dir|
    File.write(File.join(dir, 'Package.swift'), <<~SWIFT)
      // swift-tools-version:5.9
      import PackageDescription
      let package = Package(
          name: "Consumer",
          platforms: [.iOS("15.1")],
          dependencies: [.package(url: "https://github.com/#{REPOSITORY}", exact: "#{VERSION}")],
          targets: [.target(name: "Consumer", dependencies: [#{dependencies.join(', ')}])]
      )
    SWIFT
    FileUtils.mkdir_p(File.join(dir, 'Sources/Consumer'))
    File.write(File.join(dir, 'Sources/Consumer/Consumer.swift'), "import Hyperswitch\n")
    run!('swift', 'package', '--disable-keychain', 'resolve', chdir: dir)
    fetched = Dir.glob(File.join(dir, '.build/artifacts', identity, '**/*.xcframework')).map { |path| File.basename(path, '.xcframework') }
    abort "resolving #{TAG} fetched #{fetched.uniq.size} of #{checksums.size} artifacts" unless fetched.uniq.sort == checksums.keys.sort
  end
  puts "#{TAG} resolves from https://github.com/#{REPOSITORY} with all #{checksums.size} artifacts"
end

case ARGV.shift
when 'stage' then stage(ARGV.first)
when 'draft' then draft(ARGV.include?('--allow-dirty'))
when 'publish' then publish
when 'resolve' then resolve
when 'notes' then puts notes
else abort 'usage: release.rb stage <clone> | draft [--allow-dirty] | publish | resolve | notes'
end
