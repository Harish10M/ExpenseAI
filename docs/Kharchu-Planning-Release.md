# Kharchu spending plan and payment details

## Release status

Implementation and local verification only. Production deployment and device acceptance remain open. The repository's release build currently uses the debug signing configuration. Use a proper release key for distribution.

## What changed

- Home → Edit budget and Settings → Budget & savings use the same three questions as onboarding. Choose a calendar month or payday, enter one budget amount and optionally set a savings target for each cycle. Automatic tracking is a separate final step for new users. Home shows daily spending with and without the target. Both estimates reserve unpaid bills, include today and round down to the nearest paise. They are budget estimates. No funds move. Category limits and monthly Stats remain calendar-based.
- Home → Bills & subscriptions manages upcoming payments. Repeated amounts at the same merchant in two calendar months are suggestions. A user confirms the due date and can skip, edit or stop a bill. Matching requires one unallocated expense with the same merchant and amount within five days in the active cycle. Ambiguous payments stay reserved until reviewed. Use Skip this cycle to release a reserve if a payment was recorded under another name.
- Due reminders are opt-in, inexact, local notifications around 9 AM. The app schedules up to 60 distinct dates over 12 cycles, refreshing from the ledger. The notification contains no amount or merchant. Android may delay delivery.
- Activity → Edit supports exact future merchant rules. Manage them in Settings → Merchant rules. Rules, bill preferences, dismissals and payday settings use account-specific secure storage on this device. Deleting application data or changing devices can remove those preferences.
- Activity filters cover dates, source, shared, outstanding and refunded records. SMS has a distinct source on new captures. Older rows keep their original source.
- Activity → Edit → Split or record a refund offers equal, custom or itemized shares. Choose the payer representing yourself. Receipt images can be sent for AI extraction after disclosure. Check item amounts and participants. The entire debit must be assigned before saving.
- A split is a private projection of one transaction in the owner's Groups and Balances tabs. It does not send messages or invite participants. Member IDs and names are snapshotted for the record. Payments received are manually confirmed, with undo. The original debit stays intact. Only the payer's own share is counted as spending. Refunds reduce spending in the original period. Partial repayments and refunds are separate workflows. Do not also enter those amounts as income.
- Existing standalone group expenses use direct pair balances. Opening UPI leaves the balance unchanged. Confirming receipt closes only the relevant mutual shares after a database amount check. Linked payments are settled individually to preserve partial repayment history.
- Goals → What if I skip one? previews revised installments using weekly or calendar-month schedules. Stats → Weekly recap compares equivalent weekdays. AI explanations require confirmation and send only two totals in the recap prompt.

## Rollout order

1. Start with an isolated project using the existing [Stage 1 prerequisites](Stage-1-Release-Checklist.md), transaction provenance and sync migrations. Verify the groups and group_expenses tables, owner permissions, JSON shares and settlement_status, and the status values pending, partiallyPaid and settled.
2. Coordinate a required client upgrade. [Payment details](../supabase/migrations/20261212000100_payment_details.sql) introduces apply_expense_operation_v2 and removes authenticated execution of the old write RPC. Before migration the new client queues edits locally. After migration older clients cannot upload edits. Drain old queues before cutover. Do not mix writers.
3. Apply [group settlement](../supabase/migrations/20261212000200_group_settlement.sql). Keep row-level security enabled. Check owner and non-owner behavior with separate staging accounts.
4. Check AI gateway configuration and quotas with synthetic data. Validate SMS permission declaration, privacy disclosure and production signing separately.
5. Test a clean installation and an upgrade with pending offline changes. Verify retry, replay, cross-account isolation, and a second device reading synced allocations. Stop rollout if balances diverge. Preserve both the allocation column and operation receipts during rollback. A client that ignores allocations will report gross amounts.

## Verification

Run `flutter test --no-pub`, `node test/sync_backend_test.mjs` with the local PGlite dependency, and `flutter build apk --release --no-pub`. The database fixture is local and does not exercise hosted policies or real payments.

On Android, check denied and revoked notification access, SMS paste and scan, repeated UPI alerts, notification scheduling across a reboot, camera and gallery cancellation, TalkBack and large text. Split ₹1,200 three ways, record ₹400 and ₹150 repayments, then undo the last payment. Expect personal spending of ₹400 throughout and ₹400 still owed after undo. Check CSV and both monthly and weekly totals. In the separate standalone group flow, cancel UPI and verify the debt is still open.
