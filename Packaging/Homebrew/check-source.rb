# Run inside the draft folder using Homebrew's own parser. No tap is installed.
require "formulary"

path = Pathname.pwd/"Formula/flow-macos-source.rb"
formula = Formulary.from_contents("flow-macos-source", path, path.read)
archive, = Dir.glob("FLOW-*-source-*.tar.gz")
version = archive.match(/\AFLOW-(\d+\.\d+\.\d+)-source-[0-9a-f]{12}\.tar\.gz\z/)[1]
expected = "https://github.com/vishalbg02/flow-macos/releases/download/v#{version}/#{archive}"
raise "bad release URL" unless formula.stable.url == expected
raise "bad release version" unless formula.version.to_s == version
raise "wrong source archive" unless formula.stable.checksum.to_s == File.read("SHA256SUMS").split.first
raise "missing requirements" unless formula.requirements.map(&:name).sort == %w[arch macos xcode]
puts "PASS Homebrew loaded the source formula and confirmed the version, URL, checksum and requirements"

# Exercise the real install method with a temporary prefix, outside the Cellar.
# Only the repository test harness supplies an unpacked source directory.
raise "expected one source path" unless ARGV.length == 1
begin
  source = Pathname(ARGV.fetch(0)).realpath
  raise "unexpected source directory" unless source.basename.to_s == archive.delete_suffix(".tar.gz")
  raise "missing build script" unless (source/"Scripts/build.sh").executable?
  root = source.parent/"trial-prefix"
  raise "prefix already exists" if root.exist?
  root.mkpath
  formula.define_singleton_method(:prefix) { |*_args| root }
  formula.define_singleton_method(:logs) { root/"logs" }
  raise "unexpected install prefix" unless formula.bin == root/"bin" && formula.libexec == root/"libexec"
  Dir.chdir(source) { formula.install }
  launcher = root/"bin/flow-macos"
  raise "launcher missing" unless launcher.executable?
  actual = IO.popen([launcher.to_s, "--version"], &:read).strip
  raise "launcher version mismatch" unless actual == version
  app = root/"libexec/FLOW.app"
  raise "missing helper" unless (app/"Contents/Helpers/ContactSource").executable?
  system("/usr/bin/codesign", "--verify", "--strict", "--deep", app.to_s, exception: true)
  puts "PASS temporary formula installation, local signature, helper and launcher version"
end
