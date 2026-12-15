# Quick entry verification

Scope recorded September 8, 2026. This refinement preserves the existing black/violet visual system, Outfit typography, shared shell, and floating dock.

## Implemented behavior

- Add opens an amount-first modal sheet and focuses the amount field. A positive finite amount is the only required value; merchant is optional.
- The single category chip starts at Uncategorized and opens a scrollable picker. Known merchant names receive local suggestions. An explicit category selection is retained after merchant edits and receipt import.
- Uncategorized persists by name and stays distinct from Other. Existing saved category names remain compatible.
- More details reveals date/time, optional notes, and receipt scanning. Collapsing the section preserves its values. Receipt capture records Receipt as its source; ordinary entry records Manual.
- Invalid amounts and save failures keep the sheet and entered values available for correction or retry. Successful saves dismiss the sheet and show confirmation.
- Activity uses a compact heading and responsive month summaries. Type (Expense/Income) and Source (Manual/Automatic/Receipt) remain independent filters; Automatic means notification capture.

## Explicitly deferred

The broader Stage 3 transaction-kind and category taxonomy is not implemented by this refinement. Expense and Income retain the current model semantics, with Income represented by its existing category. Transfers, refunds, reversals, and other broader transaction kinds must not be claimed as supported by the Type filter. No historical records are reclassified by the new merchant matcher.

Groups retains the approved conditional pattern: the header create icon persists, while the full centered Create action appears only when there are no groups. Group administration/payment actions continue to depend on membership, administrative permissions, and settlement state.

## Evidence and remaining verification

The implementation owner reports all 10 focused tests passing across quick entry, Home structure, and expense cards. The quick-entry tests cover amount-only persistence, the Uncategorized/Other distinction, conservative matching, manual-category precedence, details preservation, invalid amounts, save failure, a complete first Activity row at 320×640, and the Income Type filter.

Independent source review found no blocking category serialization or provider save-error issue. The implementation owner also reports all 8 repository tests passing, including Uncategorized persistence and its synchronization outbox payload. Widget tests use a recording provider; these checks do not prove real backend receipt scanning or cloud synchronization.

Device visual verification is pending at this document's initial write. Confirm keyboard clearance and the save action, category-picker scrolling, expanded details, large text, and the compact Activity viewport from the device build. Reduced-motion branches exist for entry, category selection, and details; receipt source selection still uses the default modal transition. No device or TalkBack pass is claimed here.

Home spacing refinement: the status card now occupies 57% of screen height (380–500 logical pixels), with grouped spending, remaining/monthly-limit figures, and a reduced-motion-aware 650ms progress transition. Content can grow and scroll at larger text sizes. Pixel capture remains pending while locked.

September 12: dock destination circles removed; local violet selection marker and 240ms color transition replace the moving lens, with a 130ms gentle press response. Secure-session migration now isolates authentication in expenseai_auth_v2. Confirmed legacy AEAD/BAD_DECRYPT errors allow re-authentication without deleting legacy ciphertext or financial storage. Other storage errors remain failures. Added tests for valid migration, corrupt-session recovery, locked-device propagation, and no legacy-session resurrection after sign-out.

Home overview and Stats pass: 14 focused tests passed (Home, compact entry, draft discard, category search, explicit Income, month/week boundaries, and narrow Stats layout). Focused analyzer reports no issues. Pixel captures verify Home + weekly context, keyboard-visible entry, expanded details and Stats. Production account save timing and cloud-sync Undo remain unmeasured/not implemented; screenshots use synthetic preview records.
