# Invoked with Homebrew's own Ruby environment for a local draft only.
require "cask/cask_loader"

draft = File.join(Dir.pwd, "Casks", "flow-macos.rb")
archives = Dir.glob("FLOW-*-arm64.zip")
raise "expected one archive" unless archives.size == 1
version = archives.first.match(/\AFLOW-(\d+\.\d+\.\d+)-arm64\.zip\z/)[1]
sha = File.read("#{archives.first}.sha256").split.first
cask = Cask::CaskLoader.from_content(File.read(draft))
raise "token mismatch" unless cask.token == "flow-macos"
raise "version mismatch" unless cask.version.to_s == version
raise "checksum mismatch" unless cask.sha256.to_s == sha
expected = "https://github.com/vishalbg02/flow-gestures/releases/download/v#{version}/FLOW-#{version}-arm64.zip"
raise "release URL mismatch" unless cask.url.to_s == expected
mac = cask.depends_on.macos
raise "macOS floor mismatch" unless mac.version.to_s == "15" && mac.comparator == ">="
raise "CPU mismatch" unless cask.depends_on.arch == [{ type: :arm, bits: 64 }]
artifacts = cask.artifacts.map { |entry| entry.class.name }.sort
raise "unexpected installation steps" unless artifacts == %w[Cask::Artifact::App Cask::Artifact::Uninstall]
app = cask.artifacts.find { |entry| entry.is_a?(Cask::Artifact::App) }
raise "app filename mismatch" unless File.basename(app.source.to_s) == "FLOW.app"
puts "PASS Homebrew CaskLoader parsed FLOW #{version} for Apple silicon and macOS 15+"
