# Run inside the draft folder using Homebrew's own parser. No tap is installed.
require "formulary"

path = Pathname.pwd/"Formula/flow-macos-source.rb"
formula = Formulary.from_contents("flow-macos-source", path, path.read)
archive, = Dir.glob("FLOW-*-source-*.tar.gz")
version = archive.match(/\AFLOW-(\d+\.\d+\.\d+)-source-[0-9a-f]{12}\.tar\.gz\z/)[1]
expected = "https://github.com/vishalbg02/flow-gestures/releases/download/v#{version}/#{archive}"
raise "bad release URL" unless formula.stable.url == expected
raise "bad release version" unless formula.version.to_s == version
raise "wrong source archive" unless formula.stable.checksum.to_s == File.read("SHA256SUMS").split.first
raise "missing requirements" unless formula.requirements.map(&:name).sort == %w[arch macos xcode]
puts "PASS Homebrew loaded the source formula and confirmed the version, URL, checksum and requirements"
