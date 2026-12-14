---
name: Veiled
description: A native macOS window in system light and dark, with one soft violet accent and a mint state color carried over from the Veiled site.

colors:
  primary: "#a78bfa"
  on-primary: "#15121d"
  primary-tint: "rgba(167, 139, 250, 0.16)"
  success: "#5fd49a"
  inactive: "#6f6a80"
  surface: "#ececec"
  content: "#ffffff"
  sidebar: "#e3e3e3"
  on-surface: "rgba(0, 0, 0, 0.85)"
  text-muted: "rgba(0, 0, 0, 0.5)"
  border: "rgba(0, 0, 0, 0.1)"
  error: "#ff3b30"
  on-error: "#ffffff"
  warning: "#ff9500"
  separator-strong: "#d2d2d6"

typography:
  title:
    fontFamily: "SF Pro"
    fontSize: 26px
    fontWeight: 700
    lineHeight: 32px
    letterSpacing: -0.01em
  heading:
    fontFamily: "SF Pro"
    fontSize: 17px
    fontWeight: 700
    lineHeight: 22px
  metric:
    fontFamily: "SF Pro"
    fontSize: 26px
    fontWeight: 700
    lineHeight: 32px
  headline:
    fontFamily: "SF Pro"
    fontSize: 13px
    fontWeight: 700
    lineHeight: 16px
  body:
    fontFamily: "SF Pro"
    fontSize: 13px
    fontWeight: 400
    lineHeight: 16px
  body-emphasis:
    fontFamily: "SF Pro"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 16px
  button:
    fontFamily: "SF Pro"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 16px
  caption:
    fontFamily: "SF Pro"
    fontSize: 11px
    fontWeight: 400
    lineHeight: 14px
  caption-emphasis:
    fontFamily: "SF Pro"
    fontSize: 11px
    fontWeight: 600
    lineHeight: 14px
  code:
    fontFamily: "SF Mono"
    fontSize: 11px
    fontWeight: 400
    lineHeight: 14px

rounded:
  sm: 6px
  md: 10px
  full: 9999px

spacing:
  xs: 4px
  sm: 8px
  md: 12px
  lg: 16px
  xl: 24px

components:
  page:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
  sidebar:
    backgroundColor: "{colors.sidebar}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
  card:
    backgroundColor: "{colors.content}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.md}"
    padding: "{spacing.lg}"
  text-secondary:
    backgroundColor: "{colors.content}"
    textColor: "{colors.text-muted}"
    typography: "{typography.caption}"
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    typography: "{typography.button}"
    rounded: "{rounded.sm}"
    padding: "{spacing.md}"
    height: 28px
  button-secondary:
    backgroundColor: "{colors.content}"
    textColor: "{colors.on-surface}"
    typography: "{typography.button}"
    rounded: "{rounded.sm}"
    padding: "{spacing.md}"
    height: 28px
  sidebar-item-selected:
    backgroundColor: "{colors.primary-tint}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
    rounded: "{rounded.sm}"
    padding: "{spacing.sm}"
  badge:
    backgroundColor: "{colors.primary-tint}"
    textColor: "{colors.on-surface}"
    typography: "{typography.caption}"
    rounded: "{rounded.full}"
    padding: "{spacing.xs}"
  badge-neutral:
    backgroundColor: "rgba(111, 106, 128, 0.16)"
    rounded: "{rounded.full}"
  search-field:
    backgroundColor: "{colors.content}"
    textColor: "{colors.text-muted}"
    typography: "{typography.body}"
    rounded: "{rounded.sm}"
    height: 28px
  switch-on:
    backgroundColor: "{colors.primary}"
    rounded: "{rounded.full}"
    height: 22px
  switch-off:
    backgroundColor: "{colors.separator-strong}"
    rounded: "{rounded.full}"
    height: 22px
  banner-warning:
    backgroundColor: "{colors.content}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.md}"
  path:
    backgroundColor: "{colors.content}"
    textColor: "{colors.text-muted}"
    typography: "{typography.code}"
  meter-excluded:
    backgroundColor: "{colors.primary}"
    height: 6px
    rounded: "{rounded.full}"
  meter-kept:
    backgroundColor: "{colors.success}"
    height: 6px
    rounded: "{rounded.full}"
  meter-other:
    backgroundColor: "{colors.inactive}"
    height: 6px
    rounded: "{rounded.full}"
  error-message:
    backgroundColor: "{colors.content}"
    textColor: "{colors.error}"
    typography: "{typography.caption}"
  divider:
    backgroundColor: "{colors.border}"
    height: 1px
---

## Overview

**"A veil over a native window."** The window belongs to macOS: its backgrounds, text, separators, and status colors are the system's own, so it follows the person's light or dark appearance without a theme of its own. Over that window lies one thin layer of identity, the soft violet and mint of the Veiled site, which marks only the actions and the state of the exclusions.

The register is product. The app sits in the menu bar and in a small settings window, and it should read as part of the system rather than a tool from outside. Density follows macOS settings panes: 13px body text, compact controls, grouped cards on the window background.

The trade-off is a weak signature. Most pixels come from the system, so the identity lives in a small number of violet controls and in the three-color backup meter. The system gives up a custom canvas in exchange for looking at home on macOS.

**The Native Canvas Rule.** Every window, panel, text, and separator color resolves from the macOS semantic colors at runtime; the identity colors never paint a background larger than a control.

## Product

Veiled is a macOS menu bar app for reviewing and managing development folders excluded from Time Machine backups. Its overview shows the exclusions, saved space, and the state of the daily scan and configuration. The app also offers a preview before a manual scan applies changes.

## Audience and voice

The app serves people who use Time Machine without the terminal and developers who want a quick view of the same information. When their needs differ, the app prioritizes people who do not use the terminal. Interface language should make actions and their effects clear.

## Mood

Keep the interface clean and avoid crowding information. Use the spacing and density of a native macOS utility.

## Brand

Use the macOS system palette and controls, with Veiled's violet and mint identity as described below.

## References

- Linear: use its clean presentation and avoid crowded information; avoid collapsible sidebar sections.
- Finder: use its sidebar as a reference; avoid its top toolbar.
- Setapp: use its sidebar as a reference; do not put the user name in Veiled's sidebar.
- Copilot Runway: use its distribution of information and segmented bar as references; avoid its semicircular progress indicator.
- Timing: use its clean presentation; graphs may be considered. Avoid its timeline.

## Constraints

The app runs on macOS, supports light and dark appearances, and uses native system controls and motion. The product does not send usage data off the machine.

## Decisions log

- 2026-12-14: Record the reference preferences above for future design work.

## Open questions

- Which graphs, if any, should the app show?

## Colors

The window palette is the macOS semantic palette. The frontmatter records its light values so tokens can be checked; at runtime each one maps to the system color of the same job and follows the appearance setting.

- **Window Grey** (`surface`): the window background behind the content column, macOS window background color. Light `#ececec`, dark `#323232`.
- **Sidebar Grey** (`sidebar`): the sidebar background, one step darker than the window so the sidebar reads as its own column. Light `#e3e3e3`, dark `#282828`.
- **Content White** (`content`): cards, lists, and fields that sit on the window, macOS control background color. Light `#ffffff`, dark `#1e1e1e`.
- **Label Ink** (`on-surface`): primary text, macOS label color. Light black at 85% opacity, dark white at 85%.
- **Secondary Label** (`text-muted`): captions, paths, and supporting values, macOS secondary label color. Light black at 50%, dark white at 55%.
- **Separator** (`border`): hairlines between rows and around cards, macOS separator color. Light black at 10%, dark white at 10%.
- **System Red** (`error`) and **System Orange** (`warning`): failure and attention states, macOS system red and orange. Light `#ff3b30` and `#ff9500`, dark `#ff453a` and `#ff9f0a`. `on-error` is white in both appearances.

The identity palette comes from the Veiled site and keeps the same value in light and dark.

- **Lavender Veil** (`primary`): the primary action, the selected state, the toggle on state, and the excluded share of the backup meter. `#a78bfa`.
- **Night Ink** (`on-primary`): text and icons on the violet fill. `#15121d`.
- **Veil Tint** (`primary-tint`): the violet at 16% opacity, for the selected sidebar row and for badges. It composites over the system surface, so it reads lighter in light mode and deeper in dark mode.
- **Mint** (`success`): content kept in the backup and the success state. `#5fd49a`.
- **Dusk Grey** (`inactive`): the remaining share of the backup meter and other neutral data that is neither excluded nor kept. `#6f6a80`.
- **Dusk Hairline Strong** (`separator-strong`): the border of tables and fields and the off switch track, one step stronger than the hairline. Light `#d2d2d6`, dark `#48484c`.

Depth in dark mode comes from the system: the window background goes lighter than the content background, the opposite of light mode, and the violet and mint stay the same value on both.

## Typography

One typeface, SF Pro, the macOS system font, delivered by the system with no download. SF Mono, also from the system, sets file paths and folder names, because those are literal strings the person may compare with what they see in Finder.

The scale follows the macOS built-in text styles: Large Title for window titles and metrics (26/32), Title 2 for section headings (17/22), Headline and Body for labels and reading text (13/16), and Subheadline for captions and paths (11/14). Each role keeps the style's line height in points. The ratio between body and caption is about 1.18. Weights follow the style's regular and emphasized weights: 400 for reading text; 600 for buttons, emphasized values, and emphasized captions; 700 for titles, section headings, metrics, and headlines. Bold never appears at 11px, where the emphasized weight is 600. The system font applies its own optical sizing and tracking; only the 26px title tightens to -0.01em. Metrics use tabular numerals so sizes line up in tables and in the meter legend.

## Layout

Spacing follows a 4px base: 4, 8, 12, 16, and 24. The settings window has a fixed sidebar of about 186px and a content column with 24px margins. Content groups in cards with 16px padding and 12px between cards. Rows inside a card are separated by a hairline, not by spacing alone. The menu bar popover is about 350px wide with 16px padding and hairlines between its sections.

## Elevation & Depth

The window and the popover take the system's own shadow and vibrancy; the app adds no shadow of its own. Inside the window, depth comes from tone: content cards on the window background, edged with a 1px separator hairline. Sheets and alerts use the system presentation.

## Shapes

Corners follow three tiers. Controls, sidebar rows, and fields take 6px. Cards and grouped lists take 10px. Badges, toggles, and the meter bars take a full pill. Borders are always 1px hairlines in the separator color. Icons are SF Symbols at the weight of the text next to them, never filled with the accent unless they mark the selected or active state.

## Components

- **page**: the window background with system text; no border.
- **sidebar**: the darker sidebar column at the window's leading edge, full height, with no border against the content column.
- **card**: content background, 1px separator border, 10px corners; holds grouped rows split by dividers.
- **text-secondary**: secondary label for captions and supporting values inside cards.
- **button-primary**: violet fill with night ink text, 28px tall. Hover darkens the fill by 8% lightness; pressed darkens by 14%; focus uses the system focus ring tinted with the accent (3px outline, 3px offset); disabled drops to 40% opacity. One per view. The update check reuses it across its states: the initial label, a checking state that holds the button while the check runs, and an up-to-date state that reads in the disabled appearance.
- **button-secondary**: content background, 1px separator border, system label text; hover and pressed follow the system push-button behavior.
- **sidebar-item-selected**: veil tint behind the row; the row's SF Symbol takes the violet, the label stays system text.
- **badge**: veil tint pill with caption text, for small status labels.
- **badge-neutral**: dusk tint pill for the re-applied state. Light text is Dusk Grey darkened for contrast (`#4b4759`), dark text is the content tone (`#ececef`).
- **search-field**: content background, 1px `separator-strong` border, 28px tall, 6px corners; a system magnifying glass at the leading edge in secondary label, placeholder in secondary label.
- **switch-on, switch-off**: 36x22 pill track, 11px thumb. On takes the violet; the thumb is white in light and the content tone in dark. Off takes `separator-strong` with a light thumb. The transition is the system toggle's own.
- **banner-warning**: content card with a 1px System Orange border, a warning SF Symbol, an emphasized headline with a caption under it, and one primary action button. Used for missing disk access, where the popover and the dashboard show it together.
- **path**: SF Mono caption in secondary label color, truncating in the middle.
- **meter-excluded**, **meter-kept**, **meter-other**: segments of one 6px bar with pill ends, in violet, mint, and dusk grey; a legend dot of the same color sits before each value.
- **error-message**: caption text in system red under the field it concerns; the field border also turns system red.
- **divider**: 1px separator hairline between rows and popover sections.

The app menu is the system menu: body-size items with system icons, no custom styling; it carries the entry that opens the dashboard. The applied-scan result view repeats the preview's change groups and closes with a single primary action.

## Do's and Don'ts

- Do resolve every background, text, and separator color from the macOS semantic colors, so the window changes with the appearance setting.
- Don't paint a window, sidebar, or section in violet, or use the violet for body text and links; the accent marks actions and state only.
- Don't paint attention or failure states in the accent; they use the system orange and red on a content card with a system-colored border.

## Motion

Motion is the system's own: sheet presentation, popover appearance, toggle and sidebar selection transitions. The app adds no custom animation, and the meter changes its segments without animating.
