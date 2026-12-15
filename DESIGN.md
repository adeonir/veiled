---
name: Veiled
description: A native macOS window in system light and dark, with one soft violet accent and a mint state color carried over from the Veiled site.

colors:
  violet-50: "#f5f3ff"
  violet-100: "#ddd4ff"
  violet-200: "#c5b4ff"
  violet-300: "#af93ff"
  violet-400: "#9778e8"
  violet-500: "#8060cd"
  violet-600: "#6a49b4"
  violet-700: "#56319b"
  violet-800: "#421882"
  violet-900: "#2f0066"
  violet-950: "#1b003f"
  primary: "#8060cd"
  primary-pressed: "#6949b0"
  on-primary: "#ffffff"
  accent-soft: "#a78bfa"
  primary-tint: "rgba(167, 139, 250, 0.16)"
  success: "#188a50"
  success-tint: "#ddf1e7"
  on-success-tint: "#246e53"
  mint: "#5fd49a"
  inactive: "#6f6a80"
  control-fill: "rgba(0, 0, 0, 0.06)"
  control-fill-pressed: "rgba(0, 0, 0, 0.12)"
  group-fill: "rgba(0, 0, 0, 0.04)"
  error-tint: "rgba(255, 69, 58, 0.12)"
  status-off: "#d70015"
  destructive: "#b92e29"
  scrim: "rgba(0, 0, 0, 0.2)"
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
  meter-1: "#009b5d"
  meter-2: "#ff8531"
  meter-3: "#809bce"
  meter-4: "#eb534e"
  meter-5: "#eab308"
  meter-other: "#808080"
  window-close: "#ff5f57"
  window-minimize: "#febc2e"
  window-zoom: "#28c840"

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
    fontSize: 10px
    fontWeight: 400
    lineHeight: 14px
  code-body:
    fontFamily: "SF Mono"
    fontSize: 12px
    fontWeight: 400
    lineHeight: 16px

rounded:
  sm: 6px
  md: 8px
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
    backgroundColor: "{colors.group-fill}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.md}"
    padding: "{spacing.lg}"
  table:
    backgroundColor: "{colors.content}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
    rounded: "{rounded.md}"
  table-row-alternate:
    backgroundColor: "{colors.group-fill}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
    height: 24px
  table-section:
    backgroundColor: "{colors.content}"
    textColor: "{colors.text-muted}"
    typography: "{typography.caption-emphasis}"
    height: 22px
  checkbox-on:
    backgroundColor: "{colors.primary}"
    rounded: 4px
    size: 14px
  checkbox-off:
    backgroundColor: "{colors.content}"
    rounded: 4px
    size: 14px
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
    backgroundColor: "{colors.control-fill}"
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
  badge-success:
    backgroundColor: "{colors.success-tint}"
    textColor: "{colors.on-success-tint}"
    typography: "{typography.caption-emphasis}"
    rounded: "{rounded.full}"
    padding: "{spacing.xs}"
  search-field:
    backgroundColor: "{colors.content}"
    textColor: "{colors.text-muted}"
    typography: "{typography.body}"
    rounded: "{rounded.sm}"
    height: 28px
  switch-on:
    backgroundColor: "{colors.accent-soft}"
    rounded: "{rounded.full}"
    height: 22px
  switch-off:
    backgroundColor: "{colors.separator-strong}"
    rounded: "{rounded.full}"
    height: 22px
  banner-error:
    backgroundColor: "{colors.error-tint}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.md}"
  status-dot-on:
    backgroundColor: "{colors.success}"
    rounded: "{rounded.full}"
    size: 6px
  status-dot-off:
    backgroundColor: "{colors.status-off}"
    rounded: "{rounded.full}"
    size: 6px
  path:
    backgroundColor: "{colors.content}"
    textColor: "{colors.text-muted}"
    typography: "{typography.code}"
  meter-1:
    backgroundColor: "{colors.meter-1}"
    height: 6px
    rounded: "{rounded.full}"
  meter-2:
    backgroundColor: "{colors.meter-2}"
    height: 6px
    rounded: "{rounded.full}"
  meter-3:
    backgroundColor: "{colors.meter-3}"
    height: 6px
    rounded: "{rounded.full}"
  meter-4:
    backgroundColor: "{colors.meter-4}"
    height: 6px
    rounded: "{rounded.full}"
  meter-5:
    backgroundColor: "{colors.meter-5}"
    height: 6px
    rounded: "{rounded.full}"
  meter-other:
    backgroundColor: "{colors.meter-other}"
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

The register is product. The app sits in the menu bar and in a small settings window, and it should read as part of the system rather than a tool from outside. Density follows macOS settings panes: 13px body text, compact controls, grouped boxes on the window background.

The trade-off is a weak signature. Most pixels come from the system, so the identity lives in a small number of violet controls and in the backup meter. The system gives up a custom canvas in exchange for looking at home on macOS.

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

**The Native Platform Rule.** Veiled is a native macOS app, not a web app: every component, state, and layout follows the macOS Human Interface Guidelines and the behavior of the matching system control, and web patterns do not apply — no hover states on buttons, no outline buttons, no spinners inside buttons, no dashboard cards with shadows, no text links with arrows, and no custom-drawn tables.

## Decisions log

- 2026-12-14: Record the reference preferences above for future design work.
- 2026-12-15: Record that Veiled is a native macOS app and that web design guidelines do not apply.

## Open questions

- Which graphs, if any, should the app show?

## Colors

The window palette is the macOS semantic palette. The frontmatter records its light values so tokens can be checked; at runtime each one maps to the system color of the same job and follows the appearance setting.

- **Window Grey** (`surface`): the window background behind the content column, macOS window background color. Light `#ececec`, dark `#323232`.
- **Sidebar Grey** (`sidebar`): the sidebar background, one step darker than the window so the sidebar reads as its own column. Light `#e3e3e3`, dark `#282828`.
- **Content White** (`content`): tables and fields that sit on the window, macOS control background color. Light `#ffffff`, dark `#1e1e1e`.
- **Label Ink** (`on-surface`): primary text, macOS label color. Light black at 85% opacity, dark white at 85%.
- **Secondary Label** (`text-muted`): captions, paths, and supporting values, macOS secondary label color. Light black at 50%, dark white at 55%.
- **Separator** (`border`): hairlines under table headers, around tables, and between popover sections, macOS separator color. Light black at 10%, dark white at 10%.
- **System Red** (`error`) and **System Orange** (`warning`): failure and attention states, macOS system red and orange. Light `#ff3b30` and `#ff9500`, dark `#ff453a` and `#ff9f0a`. `on-error` is white in both appearances.
- **Red Wash** (`error-tint`): system red `#ff453a` at 12%, the fill of the permission banner and the invalid pill in both appearances.
- **Control Fill** (`control-fill`): the translucent fill of secondary buttons, macOS control fill. Light black at 6%, dark white at 10%.
- **Control Fill Pressed** (`control-fill-pressed`): the pressed fill of secondary buttons. Light black at 12%, dark white at 12%.
- **Group Fill** (`group-fill`): the translucent fill of grouped boxes and of alternate table rows. Light black at 4%, dark white at 5%.
- **Signal Red** (`status-off`): the off state of the scan status dot and the text of the invalid pill. Light `#d70015`, dark `#ff6961`.
- **Destructive** (`destructive`): the fill of destructive actions such as Remove All. `#b92e29` in both appearances.
- **Scrim** (`scrim`): the dim over the window behind a sheet. Light black at 20%, dark black at 40%.

The identity palette comes from the Veiled site. Violet keeps the same value in light and dark; the success green darkens in light mode so a loose icon on the window keeps a 3:1 contrast.

- **Violet scale** (`violet-50` … `violet-950`): the OKLCH reference ramp shown in the mockup's color scale, with `violet-500` equal to `primary`; the app uses the semantic tokens below.
- **Deep Veil** (`primary`, `primary-pressed`): the primary button fill and the focus ring `#8060cd`, pressed fills at `#6949b0`.
- **White** (`on-primary`): text and icons on the violet fill. `#ffffff`.
- **Lavender Veil** (`accent-soft`): the mark's outline and the toggle on state. `#a78bfa`.
- **Veil Tint** (`primary-tint`): the lavender at 16% opacity, for the selected sidebar row and for badges. It composites over the system surface, so it reads lighter in light mode and deeper in dark mode.
- **Forest** (`success`, `success-tint`, `on-success-tint`): the success state on loose icons, the on state of the scan status dot, and the Active and Valid status pills. `success` is Light `#188a50`, dark `#5fd49a`; the pill wash and text are Light `#ddf1e7` and `#246e53`, dark `#203b33` and `#68d4a3`.
- **Mint** (`mint`): the mint accent carried over from the Veiled site. `#5fd49a` in both appearances.
- **Dusk Grey** (`inactive`): neutral data that is neither excluded nor kept. `#6f6a80`.
- **Dusk Hairline Strong** (`separator-strong`): the border of tables and fields and the off switch track, one step stronger than the hairline. Light `#d2d2d6`, dark `#48484c`.
- **Backup meter** (`meter-1`, `meter-2`, `meter-3`, `meter-4`, `meter-5`, `meter-other`): pure colors for the backup impact segments, from the largest folder to the smallest: green `#009b5d`, orange `#ff8531`, blue `#809bce`, red `#eb534e`, yellow `#eab308`, and gray `#808080` for the other folders.
- **Window controls** (`window-close`, `window-minimize`, `window-zoom`): the red, yellow, and green traffic lights drawn in the window mockups. `#ff5f57`, `#febc2e`, `#28c840`.

Depth in dark mode comes from the system: the window background goes lighter than the content background, the opposite of light mode, and the violet and mint stay the same value on both.

## Typography

One typeface, SF Pro, the macOS system font, delivered by the system with no download. SF Mono, also from the system, sets file paths and folder names, because those are literal strings the person may compare with what they see in Finder. SF Mono runs 1pt below the SF Pro text beside it, because its taller lowercase and fixed width read larger at the same size: 12px next to 13px body text, 10px next to 11px captions.

The scale follows the macOS built-in text styles: Large Title for window titles and metrics (26/32), Title 2 for section headings (17/22), Headline and Body for labels and reading text (13/16), and Subheadline for captions and paths (11/14). Each role keeps the style's line height in points. The ratio between body and caption is about 1.18. Weights follow the style's regular and emphasized weights: 400 for reading text; 600 for buttons, emphasized values, and emphasized captions; 700 for titles, section headings, metrics, and headlines. Bold never appears at 11px, where the emphasized weight is 600. The system font applies its own optical sizing and tracking; only the 26px title tightens to -0.01em. Metrics use tabular numerals so sizes line up in tables and in the meter legend.

## Layout

Spacing follows a 4px base: 4, 8, 12, 16, and 24. The settings window has a fixed sidebar of about 186px and a content column with 24px margins. Content groups in grouped boxes with 16px padding and 12px between boxes. Lists of folders sit in a table with 24px rows and alternating row fills; the table takes the remaining height of the content column and scrolls on its own while the header and the grouped boxes stay fixed. The menu bar popover is about 350px wide with 16px padding and hairlines between its sections.

## Elevation & Depth

The window and the popover take the system's own shadow and vibrancy; the app adds no shadow of its own. Inside the window, depth comes from tone alone: grouped boxes take a translucent group fill over the window background, with no border and no shadow. Sheets and alerts use the system presentation.

## Shapes

Corners follow three tiers. Controls, sidebar rows, and fields take 6px. Grouped boxes, tables, and banners take 8px. Badges, toggles, and the meter bars take a full pill. Borders are always 1px hairlines in the separator color. Icons are SF Symbols at the weight of the text next to them, never filled with the accent unless they mark the selected or active state.

## Components

- **page**: the window background with system text; no border.
- **sidebar**: the darker sidebar column at the window's leading edge, full height, with no border against the content column.
- **card**: a grouped box in the translucent group fill, no border, no shadow, 8px corners. A metric inside it uses the metric style in the primary label color, never in an identity color.
- **table**: the system table on the content background, 1px separator border, 8px corners; an 11px secondary-label header row over a hairline, 24px body rows in body text, a folder SF Symbol before the name, the path in its own column in 12px SF Mono, and sizes right-aligned in tabular numerals. **table-row-alternate** fills every other row with the group fill. A table that edits a list ends in a "+ −" footer; "−" is disabled while no row is selected. An empty table, or a search with no results, shows a centered headline and a caption in place of the rows.
- **table-section**: a 22px row with an emphasized caption in secondary label that groups the rows under it, such as the change groups of the scan preview.
- **checkbox-on**, **checkbox-off**: the system checkbox, 14px with 4px corners; on is the violet with a white check, off is the content background with a hairline border. In the scan preview a checkbox leads each row so the person can skip a change.
- **text-secondary**: secondary label for captions and supporting values inside cards.
- **button-primary**: violet fill with white text, 28px tall, no border. States are default, pressed (`primary-pressed`), focus (a 3px ring outside the button in the violet at 50%, shown only during keyboard navigation), and disabled (40% opacity). There is no hover state and no loading state: work in progress disables the button and shows a small progress indicator beside it. One per view; an SF Symbol leads the label only when it says what the action does.
- **button-secondary**: translucent control fill, no border, system label text, 28px tall; pressed uses `control-fill-pressed`, and focus and disabled follow the primary button. Secondary actions such as opening the dashboard or managing exclusions use it.
- **button-destructive**: destructive fill with white text, 28px tall, no border; states follow the primary button. Used for confirming Remove All.
- **sidebar-item-selected**: veil tint behind the row; the row's SF Symbol takes the violet, the label stays system text.
- **badge**: veil tint pill with caption text, for small status labels.
- **badge-neutral**: dusk tint pill for the re-applied state. Light text is Dusk Grey darkened for contrast (`#4b4759`), dark text is the content tone (`#ececef`).
- **badge-success**: success-tint pill with on-success-tint text, for the Active and Valid status labels.
- **search-field**: content background, 1px `separator-strong` border, 28px tall, 6px corners; a system magnifying glass at the leading edge in secondary label, placeholder in secondary label.
- **switch-on, switch-off**: 36x22 pill track, 11px thumb. On takes Lavender Veil (`accent-soft`); the thumb is white in light and the content tone in dark. Off takes `separator-strong` with a light thumb. The transition is the system toggle's own.
- **banner-error**: red wash fill with a 1px system red border and 8px corners, an emphasized headline in the primary label color, a caption in secondary label under it, and one primary action button. Used for missing disk access, with the same appearance in the popover and the dashboard.
- **status-dot-on**, **status-dot-off**: a 6px circle before the scan status caption, in the success green when the daily scan is on and in signal red when it is off.
- **path**: 10px SF Mono in secondary label color beside captions, truncating in the middle; inside a table it uses the 12px code-body size.
- **meter-1**, **meter-2**, **meter-3**, **meter-4**, **meter-5**, **meter-other**: segments of the backup impact bar in pure green, orange, blue, red, yellow, and gray, assigned from the largest folder to the smallest with the other folders in gray; the popover repeats the color on each legend dot.
- **error-message**: caption text in system red under the field it concerns; the field border also turns system red.
- **divider**: 1px separator hairline between rows and popover sections.

The app menu is the system menu: body-size items with system icons, no custom styling; it carries the entry that opens the dashboard.

A manual scan opens its preview as a sheet over the overview: a bold 13px title, a caption, a table of changes grouped by table-section rows with a checkbox on each row, and a footer with the selected count, Cancel, and Apply Changes. While the changes apply, the checkboxes and buttons disable and the footer shows a progress bar with a count. When the scan finds nothing, the sheet shows an empty table message and a single Done button. When some changes fail, the sheet lists the failed folders with the reason in system red, and offers Done and Try Again. After a successful apply the sheet closes and the overview header shows a caption with the number of changes applied; there is no separate result view.

Alerts follow the system alert: a centered card with the app icon, a bold 13px title, an 11px message, and full-width stacked buttons with the primary action on top.

## Do's and Don'ts

- Do resolve every background, text, and separator color from the macOS semantic colors, so the window changes with the appearance setting.
- Don't paint a window, sidebar, or section in violet, or use the violet for body text and links; the accent marks actions and state only.
- Don't paint attention or failure states in the accent; they use the system red wash with a system red border.
- Don't apply web design guidelines; follow the macOS Human Interface Guidelines and the system controls (see the Native Platform Rule).

## Motion

Motion is the system's own: sheet presentation, popover appearance, toggle and sidebar selection transitions. The app adds no custom animation, and the meter changes its segments without animating.
