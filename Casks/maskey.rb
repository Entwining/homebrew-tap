# Rehearses the audit job.
cask "maskey" do
  version "0.0.16"
  sha256 "b1b108739e6e62202a4221c1051151f4bc790c1f5b2ee969fe20e1ea786cdd25"

  url "https://github.com/Entwining/maskey/releases/download/v#{version}/maskey-#{version}-darwin-arm64.tar.gz"
  name "Maskey"
  desc "Credentials in iCloud Keychain, passed to commands as masked variables"
  homepage "https://github.com/Entwining/maskey"

  livecheck do
    url :url
    regex(/^v(0\.\d+\.\d+)$/i)
    strategy :github_latest
  end

  # The app replaces itself with each signed release.
  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :ventura

  app "Maskey.app"
  # main.go runs the command line when the executable is invoked as mk.
  binary "#{appdir}/Maskey.app/Contents/MacOS/Maskey", target: "mk"

  # Maskey is signed ad hoc, so each version has another signing identity and Homebrew
  # cannot carry the previous one's Gatekeeper approval over. Quarantined, neither the
  # app nor the Maskey service that launchd restarts after an upgrade can start.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/Maskey.app"], must_succeed: false
  end

  # An upgrade runs the uninstall stanza too. The Maskey service stays out of it, so that
  # the job survives and launchd starts the new version; `mk uninstall` or zap removes it.
  uninstall quit: "io.github.entwining.maskey"

  # Entries live in iCloud Keychain and sync to the user's other Macs, so zap leaves them alone.
  zap launchctl: "io.github.entwining.maskey.service",
      trash:     "~/Library/Application Support/io.github.entwining.maskey"

  caveats <<~EOS
    Run `mk setup` once to install the Maskey service, which sandboxed commands,
    Bitwarden stores, and `mk grant` need. Upgrades keep it.

    Run `mk uninstall` before `brew uninstall --cask maskey`, which leaves the
    service in place.
  EOS
end
