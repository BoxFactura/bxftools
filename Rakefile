require "dotenv/load"
require "bundler/gem_tasks"
require "rake/testtask"

Rake::TestTask.new(:test) do |t|
  t.libs << "test"
  t.test_files = FileList["test/**/*_test.rb"]
end

task default: :test

namespace :payloads do
  # Runs a command in a fresh container of a distro image, with the repo at /src.
  in_container = lambda do |image, *command, mount: "", env: {}|
    engine = %w[podman docker].find { |cmd| system("command -v #{cmd} > /dev/null 2>&1") }
    abort "Install podman (or docker) to build payloads locally" unless engine

    sh engine, "run", "--rm", "-v", "#{__dir__}:/src#{mount}", "-w", "/src",
      *env.flat_map { |name, value| [ "-e", "#{name}=#{value}" ] }, image, *command
  end
  # One image per supported distro release, e.g. "ubuntu:24.04".
  images = ->(image) { image ? [ image ] : File.readlines(File.expand_path("script/platforms", __dir__), chomp: true).reject(&:empty?) }

  desc "Build bin/*.tar.gz for every image in script/platforms, or for one: rake 'payloads:build[tnef,debian:12]' (needs podman or docker). CI does this on push."
  task :build, [ :tool, :image ] do |_, args|
    images.(args[:image]).each { |image| in_container.(image, "script/build.sh", args[:tool] || "all") }
  end

  desc "Run every payload in a fresh container of each image in script/platforms, or of one: rake 'payloads:test[debian:12]'"
  task :test, [ :image ] do |_, args|
    images.(args[:image]).each { |image| in_container.(image, "script/smoke_test.sh", mount: ":ro", env: { "PRISTINE" => 1 }) }
  end

  desc "Run this machine's payloads here"
  task :smoke do
    sh File.expand_path("script/smoke_test.sh", __dir__)
  end
end

namespace :pdf do
  desc "Encrypt a bxfpdf.wasm (from wasm-pdfgen) with BXFTOOLS_KEY into lib/bxftools/bxfpdf.wasm.enc"
  task :import, [ :wasm ] do |_, args|
    require_relative "lib/bxftools"
    abort 'Usage: rake "pdf:import[path/to/bxfpdf.wasm]"' unless args[:wasm]

    encrypted = Bxftools::Cipher.encrypt(File.binread(args[:wasm]), ENV[Bxftools::Cipher::ENV_KEY])
    File.binwrite(Bxftools::Pdf::ENCRYPTED_PATH, encrypted)
    puts "#{args[:wasm]} -> #{Bxftools::Pdf::ENCRYPTED_PATH}"
  rescue Bxftools::Error => e
    abort e.message
  end
end

namespace :key do
  desc "Generate a new BXFTOOLS_KEY (re-import the module with it, and set it where the gem runs)"
  task :generate do
    require "securerandom"
    puts SecureRandom.hex(32)
  end
end
