# frozen_string_literal: true

cask "veiled" do
  version :latest
  sha256 :no_check

  url "https://github.com/adeonir/veiled/releases/latest/download/Veiled.zip"
  name "Veiled"
  desc "Automatically exclude development artifacts from Time Machine backups"
  homepage "https://github.com/adeonir/veiled"

  auto_updates true
  depends_on macos: :sequoia

  app "Veiled.app"
  binary "#{appdir}/Veiled.app/Contents/MacOS/veiled-cli", target: "veiled"

  preflight do
    brew = "#{HOMEBREW_PREFIX}/bin/brew"
    next unless File.executable?(brew)

    env = {
      "HOMEBREW_NO_ANALYTICS"   => "1",
      "HOMEBREW_NO_AUTOREMOVE"  => "1",
      "HOMEBREW_NO_AUTO_UPDATE" => "1",
    }
    installed = system_command(
      brew,
      args:         ["list", "--formula", "veiled"],
      env:          env,
      print_stdout: false,
      print_stderr: false,
      must_succeed: false,
    )
    next unless installed&.success?

    system_command(
      brew,
      args:         ["uninstall", "--formula", "--ignore-dependencies", "--force", "veiled"],
      env:          env,
      print_stdout: true,
      print_stderr: true,
      must_succeed: true,
    )
  end
end
