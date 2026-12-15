---
name: Kharchu
description: Black surfaces, geometric typography, and a floating violet action dock.
colors:
  primary: "#B18AFF"
  background: "#000000"
  surface: "#101010"
  card: "#151515"
  text: "#FAF9FC"
  secondary-text: "#B0B0B0"
  income: "#35C58A"
  expense: "#FF6B78"
typography:
  display:
    fontFamily: Outfit
    fontSize: 52px
    fontWeight: 500
    lineHeight: 1.05
    letterSpacing: -1.8px
rounded:
  search: 16px
  summary: 20px
  dock: 42px
spacing:
  transaction-padding: 13px
  screen-inset: 20px
---

# Design System: Kharchu

## Overview

The user selected the Fintora Behance reference on September 8, 2026, replacing the previous cobalt direction.

Kharchu leads with the current month’s spending. Category colors connect the breakdown to individual entries. Violet marks actions and selection, green marks income, and error colors flag budget overruns and failures. Light mode uses a deeper violet for contrast. The bundled Outfit variable font is licensed under OFL.

## Navigation

Home, Activity, Stats and Goals share a header with the Kharchu mark, shared expenses and Settings. The dock reserves space below the viewport. The center plus opens Add transaction. Groups opens from the people icon. The selection indicator moves over 240 ms and respects reduced motion.

## Home

A proportional strip and ranked categories show where money went. Show the top three first and let the user reveal the rest. Each row opens Activity with the month and category selected. Home and Stats share the same recorded spending calculation, excluding income.

Monthly spending and budget share one violet-tinted surface. Before the first expense of the month, show category shortcuts and the budget per remaining day including today. Keep all seven dates visible even in a quiet week and hide recent transactions until there is history.

The budget panel shows remaining or overspent amounts, the monthly limit and progress. The weekly summary runs Monday through Sunday. Review and sync issues precede the three most recent transactions.

## Activity

Use a continuous ledger with fine dividers, colored category icons and right-aligned signed amounts. Date sorting groups entries by local day and shows the transaction time. Amount sorting ranks the entire result set and keeps dates visible. Net is income minus expenses in the group.

Search supports text and amount comparisons. Date, status, source and type work independently. Clear all resets the search and filters. Compact layouts prioritize a full transaction row over the aggregate summary. Tapping opens editing and swipe deletion requires confirmation.

## Add

Show Expense and Income beside receipt scanning. Focus the amount field when the sheet opens. Only a positive amount is required. Merchant suggestions stay editable and manual categories take precedence. Uncategorized is distinct from Other. More details reveals date, time and notes. Keep Save above the keyboard, preserve drafts on failure and ask before discarding edits.

## Planning

Stats shows recorded monthly trends and category totals. Goals shows savings against targets and active and completed counts. Groups supports shared expenses and settlement. Use straightforward creation actions on empty screens.

The redesign previews in docs/screenshots use synthetic records. Production screens use provider data.

## Settings

Keep the main list to Spending and Preferences. Each row shows the current choice when useful. Move values below labels at compact widths or large type. Currency, appearance and export formats open selection sheets. Capture & SMS separates ongoing notification access from one-time imports. Privacy & app lock keeps optional diagnostics and the lock timeout together. Sign out stays separate and warns about unsynced changes.

Monthly budget reuses the Home summary. Category limits appear as a list with progress only for configured limits. Spending by category opens the current month’s chart and links to matching transactions.

## Motion

The launch mark settles into the Kharchu wordmark on the launcher’s black background. A single 480 ms timeline spans bootstrap and session loading. The first ready screen takes over immediately, even when the reveal is unfinished. Never retain the previous account screen behind a lock or sign-out transition.

| Interaction | Motion |
| --- | --- |
| Sign-in and setup | Reveal the incoming screen, move setup questions with the direction of travel, and keep PIN errors brief. |
| Main tabs | Move the incoming tab 12 logical pixels from its dock direction over 200 ms. Keep scroll and form state, and pause hidden tickers. |
| Detail pages and sheets | Use the shared horizontal route or vertical sheet, 260 ms in and 200 ms out. |
| Home, Activity and Stats | Reveal the category strip, resize category details, refresh filtered results once and interpolate bar heights. Keep amounts exact. |
| Add and Edit | Show a short category change and draw a check only after saving succeeds. |
| Groups and Goals | Show balances immediately. Animate progress changes and expand actions in place. Celebrate only a new goal completion. |
| Settings | Resize the security group as the timeout control appears or disappears. |

Use the shared timing and motion preferences in lib/utils/motion.dart. With Android Remove animations enabled, show the final state directly for custom reveals, charts, sheets and tab changes. No looping effects on resting screens.

The [motion preview](docs/screenshots/kharchu-motion.gif) uses Flutter-rendered frames and sample transactions. Pauses between interactions are for viewing. It excludes the native launcher and system keyboard.
