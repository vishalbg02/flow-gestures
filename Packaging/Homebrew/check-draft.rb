# Offline DSL simulation for the checked-in template. No Homebrew or tap changes.
file, asset, digest, identifier = ARGV
expected = asset.match(/\AFLOW-(\d+\.\d+\.\d+)-arm64\.zip\z/).captures.first

class Draft
  attr_reader :values

  def initialize
    @values = {}
  end

  def cask(token, &block)
    raise "unexpected cask" unless token == "flow-macos" && @values.empty?
    instance_eval(&block)
  end

  def version(*args)
    return @values.fetch(:version) if args.empty?
    @values[:version] = args.fetch(0)
  end

  [:name, :desc, :homepage, :app, :url, :sha256, :uninstall].each do |field|
    define_method(field) do |argument|
      raise "duplicate field" if @values.key?(field)
      @values[field] = argument
    end
  end

  def depends_on(argument)
    (@values[:dependencies] ||= []) << argument
  end
end

draft = Draft.new
draft.instance_eval(File.read(file), file)
values = draft.values
raise "version" unless values.fetch(:version) == expected
raise "digest" unless values.fetch(:sha256) == digest && digest.match?(/\A[a-f0-9]{64}\z/)
raise "URL" unless values.fetch(:url) == "https://github.com/vishalbg02/flow-gestures/releases/download/v#{expected}/#{asset}"
raise "artifact" unless values.fetch(:app) == "FLOW.app"
raise "uninstall" unless values.fetch(:uninstall) == { quit: identifier }
raise "platform" unless values.fetch(:dependencies) == [{ arch: :arm64 }, { macos: :sequoia }]
puts "Draft matched the archive, checksum, platform and quit-only uninstall."
