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

  preflight_steps do
    if_path_exists "Cellar/veiled", base: :homebrew_prefix do
      run "bin/brew",
          args:           ["uninstall", "--formula", "--ignore-dependencies", "--force", "veiled"],
          base:           :homebrew_prefix,
          env:            {
            "HOMEBREW_NO_ANALYTICS"   => "1",
            "HOMEBREW_NO_AUTOREMOVE"  => "1",
            "HOMEBREW_NO_AUTO_UPDATE" => "1",
          },
          print_stdout:   true,
          writable_paths: ["Cellar/veiled", "opt", "var/homebrew"],
          writable_base:  :homebrew_prefix
    end
  end
end
