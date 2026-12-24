# Veiled

A macOS app with a CLI that automatically keeps development artifacts out of Time Machine backups.

[Website](https://adeonir.github.io/veiled) · [Download](https://github.com/adeonir/veiled/releases/latest/download/Veiled.zip) · [Usage guide](GUIDE.md)

<p align="center">
  <img src="screenshots/overview.webp" width="760" alt="The Veiled dashboard, with 16.4 GB saved across eight folders and the daily scan active">
</p>

## Why

Time Machine backs up `node_modules`, `target`, `.venv`, and other folders that you can rebuild with one command. They make backups slower and larger.

Veiled finds these folders and tells Time Machine to skip them. The folders stay on your Mac, and your code stays in the backup.

## Install

```sh
brew install --cask adeonir/tap/veiled
```

Or [download Veiled.zip](https://github.com/adeonir/veiled/releases/latest/download/Veiled.zip), unzip it, and move Veiled to your Applications folder. Veiled requires macOS 15 (Sequoia) or later.

## Get started

1. Open Veiled, click its icon in the menu bar, and click **Open Dashboard**.
2. Click **Scan Now**. Veiled lists the folders it found and changes nothing yet.
3. Uncheck the folders that you want to leave as they are, then click **Apply Changes**.
4. In **Automation**, turn on **Daily scan** to cover new projects every day at 3 a.m.

<p align="center">
  <img src="screenshots/discovery.webp" width="760" alt="The Scan Now sheet, with three folders selected and the Apply Changes button">
</p>

The daily scan applies its changes without a review, including to folders that you unchecked. To keep a folder in the backup, add it to **Ignored paths** in **Scan Locations**.

## What Veiled excludes

- **Known build folders**, such as `node_modules`, `.next`, and `.venv`. A name that can also hold real data needs a file that confirms it, such as `package.json` next to `dist`.
- **Folders that git ignores**, whatever their name. Check the first scan if you keep important files in one.
- **Folders that you choose**, one by one in **Exclusions** or by name in **Rules**.

By default, scans cover your home folder except its hidden folders, Library, Downloads, Music, Movies, Pictures, and the Trash.

## Command line

The app includes the `veiled` command, which shares its settings and exclusions with the app:

```sh
veiled run --dry-run   # Show what a scan would change
veiled run             # Scan and exclude
veiled list            # List the excluded folders
veiled start           # Turn on the daily scan
veiled stop            # Turn off the daily scan
```

The [usage guide](GUIDE.md) covers every command, the configuration file, and the exact scan rules.

## Common questions

**Does Veiled delete anything?** It does not delete the folders it excludes. It only marks them for Time Machine to skip.

**Does it shrink my existing backups?** No. Exclusions affect only future backups.

**Why does it ask for Full Disk Access?** macOS restricts access to some folders. Without this access, a scan skips the folders it cannot read. You can turn it on in **System Settings > Privacy & Security > Full Disk Access**.

## Compared to Asimov

Veiled is inspired by [Asimov](https://github.com/AsimovMac/asimov), a command line tool that keeps build folders out of Time Machine. Veiled builds on the same idea and adds:

- **A Mac app** that shows what is excluded, where it is, and how much space you save.
- **A review before you apply a scan**, where you pick the folders to exclude one by one.
- **Support for `.gitignore`**, so Veiled also finds the folders that are specific to your projects.
- **A direct way back**: return a folder to the backup in the app or with `veiled remove`.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) to build Veiled and run its tests.

Veiled is available under the [MIT License](LICENSE).
