# Home and Quick Entry — implementation plan

Status: proposed, September 12, 2026. This is a planning pass, not a new UI implementation.

## Diagnosis

Home was enlarged to fill the screen rather than recomposed. BudgetStatusCard currently has a minimum height of 57% of the display, clamped to 380–500 logical pixels. This moves empty space inside the card. The budget amount, secondary figures and progress are too far apart. Adding unrelated content would weaken the earlier status-only Home decision.

Quick entry accepts an amount alone, but visually still presents a form: a 92%-height sheet, app bar, merchant field, category chip, details control, and Save. The sheet should communicate one decision: enter the amount and save. Required-field count alone does not measure ease.

## Product rules to preserve

- Shared header, dark surfaces, violet budget treatment, geometric type and the new bare-icon dock.
- Exactly one Home Add affordance: the center plus.
- Activity owns transaction history; Groups and Goals own their content.
- Recorded values must be distinguished from estimates. No fabricated advice, forecasts or sample data in production.
- Amount is the only required expense input. Unknown category remains Uncategorized.
- Local persistence determines success. Network sync must not delay entry or lose a draft.

## Phase 1 — quick entry first

Target flow: plus -> type amount -> Save. Aim for a practiced simple entry in about three seconds; measure on device, do not declare success from a widget test.

1. Replace fixed 92% height with a compact, keyboard-aware sheet that grows for details. Open directly into the native decimal keyboard. Coordinate focus and the sheet transition to avoid a second jump.
2. Default content: short title/close, large amount, one subdued Uncategorized chip, More details, and a full-width Save directly above the keyboard. No default merchant text box. No scroll required for the fast path.
3. More details reveals merchant, date/time, notes and receipt scan. Existing values persist across collapse and category selection. Merchant suggestions remain local and conservative, and never replace a manual category choice.
4. Category picker: searchable list with clear selected state. Do not mix Income into expense categories; provide an explicit optional transaction-kind choice in details while keeping Expense the default. Preserve the underlying current model; expanded Stage 3 kinds are separate work.
5. Accept sensible decimal/paste input, use the selected currency consistently, and keep the primary action reachable with enlarged text. Validate zero/invalid values without losing input.
6. Save once to local storage, dismiss after confirmed persistence, update Home immediately, show a short confirmation. Add Undo only after verifying its behavior against the sync queue, including a record already synced. Network failure keeps a valid saved local record pending sync; local failure keeps the sheet open.
7. Protect nonempty drafts against accidental swipe/back dismissal using a retained draft or a clear discard decision. Empty sheets close instantly. Saving must prevent duplicate submission and accidental route dismissal.
8. Use a single 220–280ms sheet entrance, 180–220ms details expansion and subtle success haptic. No looping cursor, bouncing amount, or animation that delays typing.

Acceptance: simple amount entry takes no extra tap to focus, requires no category/merchant action, shows Save above the keyboard, persists offline, prevents duplicate saves, retains failed drafts, and respects reduced motion.

## Phase 2 — compose Home around useful status

1. Remove display-percentage card height. Use content-driven height, roughly 280–340 logical pixels at normal phone text size, with growth for accessibility. Align the month, spent amount, remaining/limit and progress in coherent groups.
2. Give the budget progress a clear readable label and consistent denominator. The overall monthly limit remains authoritative; retain the documented legacy category-budget fallback. Amber/red states must use both text and color.
3. Inside the status card, add only one useful context line, such as days remaining. If a daily allowance is shown, label it 'Remaining budget per day' and calculate remaining budget divided by remaining calendar days; never call it safe-to-spend or a prediction. Hide it with no budget or a negative remainder.
4. Consolidate attention items under one compact area below the card. Prioritize blocked storage/sync, records needing review, then missing setup. Show a count and the most important actionable item with access to the remaining items. Do not hide a blocking error behind a low-priority prompt.
5. A missing monthly budget earns a genuine setup state and Set monthly limit action, rather than an unavailable meter. This is a deliberate conditional exception to the old no-shortcuts rule, not an always-visible Budget tab shortcut.
6. Keep permission education dismissible and relevant; routine successful sync should be quiet. Do not manufacture an 'all caught up' card just to fill space.
7. Make loading, first-use, normal, nearly exhausted, over-budget, offline/pending sync, and review-needed states all intentional. Distinguish unavailable data from zero spend.

Recommended composition: shared header -> compact budget status -> conditional attention -> breathing room -> dock. A normal Home should remain calm, but the information should no longer be stretched apart.

## Possible additions, ranked

| Addition | Recommendation | Reason / constraint |
| --- | --- | --- |
| Days left in month | First pass, inside budget card | Real context, minimal visual cost |
| Remaining budget per day | Optional status line | Arithmetic only; needs precise label and month-end tests |
| Missing-budget setup | First pass, conditional | Resolves an actual incomplete state |
| Review count and urgent sync status | First pass, consolidate existing UI | Gives Home a useful action when needed |
| This-week spending trend | Later, only if Home needs a broader purpose | Real daily buckets and empty states; replaces space rather than becoming a stack of widgets |
| Largest spending category | Later, choose this OR weekly trend | One secondary question; avoid duplicating full Insights |
| Same-period last-month comparison | Later | Requires comparable complete data and clear partial-month labeling |
| Upcoming bills/subscriptions | Defer | No reliable schedule source established; do not infer obligations from one transaction |
| AI advice, projected balance, savings score | Defer | Needs explainable, validated data and explicit separation from actual records |
| Recent transactions, Groups banner, Goals preview, shortcut pills, second Add | Exclude | Reverses the agreed tab structure and adds clutter |

If a secondary module is selected later, revise the earlier status-only Home contract explicitly and choose one module, not all candidates.

## Delivery sequence and review gates

1. Capture current Home and default entry on the real device after sign-in. Separate production captures from the existing sample-data preview.
2. Implement entry height/focus/default hierarchy first. Check default, expanded, category picker, error, and keyboard-visible states before polishing Home.
3. Recompose Home and its first-use/attention variants using existing recorded data.
4. Add focused tests for month boundaries, budget states, drafts, repeat Save taps and offline persistence. Check 320px and typical Pixel width, large text, light/dark themes and reduced motion.
5. One batched visual pass, one correction pass. Capture Home variants plus collapsed/expanded entry and a short interaction recording. Verify tab switching and opening entry remain smooth on device; screenshots alone cannot prove motion quality.
6. Build and install without clearing data. Verify saved entry survives reopening and updates the correct account. Record remaining limitations honestly.

Done means Home has intentional proportions and only justified content, and quick entry feels like a short action rather than a full-screen form. Aesthetic preference is reviewed from screenshots; speed and reliability are reviewed from actual interactions.

## Implementation update — September 12
Implemented compact amount-first entry, searchable categories, explicit income entry, discard protection, content-sized budget card, budget-load error distinction, and prioritized attention. Following renewed feedback that Home was still empty, its scope now includes one recorded weekly spending summary and a Stats link. Stats foundation is implemented with month navigation, recorded totals, daily bars and categories. Undo and timed production entry measurement remain follow-up work; no three-second performance claim is made. No speculative AI or bill forecast modules were added.

