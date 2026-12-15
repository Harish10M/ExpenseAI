# Kharchu product review · 12 December 2026

**Recommendation** — Make Kharchu the easiest way for a student or first-job earner to answer “How much did I actually spend, who still owes me, and what have I already promised to pay?”

Keep the visual design and five dock targets. Spend the next release on confidence in the numbers and navigation. Then build one connected experience around a shared UPI payment. Only after those numbers reconcile should Kharchu project what remains until payday.

## Evidence and limits

I reviewed the current working tree including uncommitted changes, the [product brief](../PRODUCT.md), the [Kharchu Home capture](screenshots/kharchu-home.png), Flutter screens, providers, models, migrations, tests and release notes in this repository. I compared published product documentation, release notes and store listings. The comparison is by job and audience, without a market-share ranking. A published feature can vary by country, plan or platform. I did not test competitor accounts, run this build on a phone, examine production data or interview users. Priorities and effort are judgments to test.

## Where competing products set expectations

| Reference | What the evidence shows | Decision for Kharchu |
|---|---|---|
| [axio India](https://www.axio.co.in/faq?4d8d3a32_page=1&81e4015d_page=11) | SMS expense tracking and group settlement coexist. | The feature combination alone is familiar. Reduce the work between capturing a debit and settling it. |
| [Fold](https://fold.money/releases) | A payment can be divided into personal and lent portions. Its release history also describes partial repayments and recurring rules. | Closest benchmark for shared cash flow. Test whether one linked group record, visible from both Activity and Groups, saves steps. |
| [Splitwise Pro](https://kb.splitwise.com/pro/what-is-splitwise-pro) | A scanned receipt can assign individual items to diners. | Start with equal and custom shares. Add item assignment only if users frequently change equal splits. Keep basic participation simple. |
| [Monarch rules](https://help.monarch.com/hc/en-us/articles/360048393372-Transaction-Rules) | Conditions on transaction details can rename merchants and change categories. | When a recurring UPI name is corrected, offer a narrow future rule and show exactly what will match. |
| [Copilot](https://help.copilot.money/en/articles/5325170-refund-and-reimbursement-transactions) | A reimbursement can offset the relevant spending category, even as part of a larger payment. | Give refunds and repayments explicit treatment so they don't inflate salary or distort category trends. |
| [PocketGuard](https://pocketguard.com/help/leftover/) | Its remainder incorporates planned obligations and income. | Separate the current spending limit from a future plan that reserves upcoming commitments. |
| [YNAB](https://support.ynab.com/how-to-use-targets-rk5kkI9ks) | Targets can follow weekly, monthly, yearly or custom schedules. | Let someone with a weekly allowance and someone on monthly payroll use different contribution schedules. |
| [AutoHisaab](https://play.google.com/store/apps/details?hl=en&id=com.autohisaab.app) | A smaller Indian comparator markets on-device SMS processing without an account link or upload. | Explain the boundary between message processing, saved records, cloud sync and optional AI before asking for access. |

**Two concrete failure cases worth testing.** In the [Indian axio listing](https://play.google.com/store/apps/details?hl=en-IN&id=com.daamitt.walnut.app), an August 2026 reviewer reported a bank going undetected even after rescanning. A July reviewer suspected card purchases and bill settlements were both counted. These are individual reports, useful as test scenarios only. Kharchu [already filters some self-transfers and card payments](../lib/services/notification_parser_service.dart). Test variations in phrasing, delayed messages and overlapping sources before changing the parser.

## 1 · Make every total explainable

![Kharchu Home with synthetic December data](screenshots/kharchu-home.png)

The current screen earns its space. Keep the dominant amount, proportional category strip, three ranked rows and weekly pattern. The biggest opportunity is to let someone follow a number back to its source.

| Current behavior | Proposed change | Acceptance check |
|---|---|---|
| [Home](../lib/screens/home_screen.dart) places attention items after both summaries. | Put a single conditional line near the total for known gaps. “Some payments may be missing · Check capture.” Keep generic review work in Activity. | A disabled listener after opt-in, failed load and local edits waiting to upload each get different treatment. A user who chose manual tracking sees no recurring warning. |
| [Budget](../lib/widgets/budget_status_card.dart) subtracts recorded spending from a monthly limit. A daily figure appears at zero spend. | Say “₹8,923 left in December’s budget.” Show the daily calculation on demand throughout the month with days remaining and assumptions. | No implication of a bank balance. Handle missing limits, over-budget states and the last day of the month. |
| [Weekly card](../lib/widgets/weekly_spending_card.dart) opens monthly Stats. [Activity](../lib/screens/transactions_screen.dart) uses a rolling seven-day filter. | Tap the weekly total for the exact Monday–Sunday interval. Tap a bar for that local date. Allow the same date range from Stats categories. | A week spanning two months, a zero-spend day, and December–January all reconcile to their source rows. Back preserves the original month and scroll position. |
| The [expense card](../lib/widgets/expense_card.dart) can label an SMS by matching a note. The [provider](../lib/providers/expense_provider.dart) stores it as a notification, so Activity cannot filter SMS separately. | Add SMS as a source across the [database](../supabase/migrations/20260905_transaction_provenance.sql), sync, local storage, export, badges and filters. Deploy reader support and schema before new writes. | An imported SMS stays identifiable after offline edits and sync. Preserve ambiguous historical records instead of guessing from editable notes. |
| [Review](../lib/screens/edit_expense_screen.dart) is tied to saving edits. The capture path flags the Other category. | Offer “Looks right”, “Change”, and a reason for review. Only show “Link existing” for a plausible duplicate. Provide undo. | Both genuine ₹50 tea purchases survive. A UPI notification and bank SMS for the same purchase can resolve to one expense. |

**Capture details** should show access state, last successful capture, any known interruptions and a route to the existing [30-day scan or paste flow](../lib/screens/transaction_sms_screen.dart). Silence alone cannot prove failure. Never advertise complete coverage. Keep source text out of diagnostics. For a repeat merchant correction, offer “Use Groceries for future payments to Ravi Stores?” with a preview, undo and rule management. Exclude generic payment processors and ambiguous personal names by default.

**Release dependency.** The [manifest](../android/app/src/main/AndroidManifest.xml) requests READ_SMS. [Google Play](https://support.google.com/googleplay/android-developer/answer/10208820?hl=en) lists SMS money management as a restricted permission exception subject to review and declaration. Verify eligibility and disclosure for the actual release. Retain paste and manual entry if denied. Separately verify the [existing backend rollout checklist](Stage-1-Release-Checklist.md) before relying on cross-device sync. Production status was not checked.

## 2 · Connect one payment to the people who shared it

**Prototype this before adding another destination.** In Activity, open a captured payment, choose “Split with group”, select Flatmates, verify participants and shares, then save. The original payment now opens the linked expense. Groups links back to that payment. Show a small shared balance on Home only when there is something actionable. Keep the people icon and test a visible label.

| Event | Net cash out so far | Personal food spend | Still owed to you |
|---|---:|---:|---:|
| Pay ₹1,200 and confirm an equal split among three including you | ₹1,200 | ₹400 | ₹800 |
| One friend returns ₹400 | ₹800 | ₹400 | ₹400 |
| The other returns ₹150 | ₹650 | ₹400 | ₹250 |
| Final ₹250 arrives | ₹400 | ₹400 | ₹0 |

The budget counts ₹400 after confirmation. The cash view reflects the full debit until repayments arrive. A repayment clears money owed and never becomes salary. Show both figures with a short explanation. If the user owes someone else, show their share once and match the outgoing settlement to it. Never assume an unpaid share is spendable cash.

**Engineering boundary.** [GroupService](../lib/services/group_service.dart) already handles shares, balances and settlement suggestions. [MonthlyStats](../lib/services/monthly_stats.dart) counts non-income records as spending. Introduce an explicit link between a personal record and a shared expense, store repayment amounts and dates, and derive personal spending consistently for Home, Activity, Stats, exports and widgets. A settled flag alone cannot represent partial repayments. Keep the original amount and private notes separate from shared fields. Use integer paise for allocations. Require shares to sum exactly, make retries safe and show the effect of unlinking before confirmation.

Start with manual repayment confirmation. Only suggest incoming matches after incoming data is reliable. Test wrong-person matches, a friend paying next month, duplicate retries, cancellation, refunds, and a ₹100 split three ways. If reliable linking takes longer, ship a read-only preview in the prototype and hold live balance changes until reconciliation passes.

## 3 · Turn history into a short plan

**Upcoming commitments.** [Subscription detection](../lib/services/subscription_service.dart) finds the same merchant and amount in two calendar months. A repeated lunch can qualify. Use this as a candidate list. Ask “Does this repeat?” with confirm, skip and stop controls. Show confirmed due dates, match posted payments once, and allow variable bills. [Monarch’s recurring beta](https://help.monarch.com/hc/en-us/articles/56439150723732-Using-Recurring-2-0-Beta) is a useful reference for separating paid, upcoming and overdue items.

**Budget example.** With ₹8,923 left in a monthly budget, ₹2,000 of unpaid bills inside that budget and ₹1,000 explicitly reserved for a goal, the flexible portion is ₹5,923. Across ten remaining days that averages ₹592.30 per day. Show the calculation on tap. When the bill posts, remove its reservation as the recorded expense increases. An overdue reimbursement adds nothing. Hide the projection when required inputs are unknown. Align dates before offering a payday view.

**Goals.** [Goals](../lib/screens/goals_screen.dart) already estimates the savings needed. Add a schedule picker and let users preview the effect of skipping a contribution or moving a deadline. Keep recorded savings separate from planned contributions. Start with a weekly allowance option before building a general forecasting engine.

**Weekly recap.** Show one verifiable observation, the rows behind it and one useful action. For example, “Food was ₹420 higher than last week. Two deliveries accounted for ₹360 of the increase.” Compare equivalent elapsed days and suppress claims when data is incomplete. Calculate numbers locally. Optional AI can explain the result, with a clear disclosure of what leaves the device. Avoid a new chat tab.

## Sequencing and validation

| Order | Scope | Relative effort | Evidence to advance |
|---|---|---|---|
| 1 | Exact date drill-down, budget label, conditional capture warning | Small | Users identify the largest day and understand what the budget means. |
| 2 | Source migration, review reasons, duplicate linking and correction rules | Medium to large | Fewer repeated corrections without silently dropping genuine purchases. |
| 3 | Split from Activity, linked balances, partial repayment | Large | Cash, spending and outstanding amounts reconcile across offline retries and month boundaries. |
| 4 | Confirmed upcoming bills, flexible budget and goal schedules | Medium to large | Users can explain the remainder and identify which commitments are included. |
| 5 | Optional recap, receipt itemization, household templates | Conditional | Advance only where observed behavior warrants the extra controls. |

Effort reflects the number of data paths and failure modes involved. The split prototype can run alongside the first usability tests. Defer investment tracking, lending, a social feed, an AI-first redesign and deeper bank integrations until a measured gap justifies their cost. If capture coverage remains the dominant problem, revisit alternative data sources ahead of advanced planning.

**First research round.** Recruit six to eight Android users split across students living with friends and early-career employees. Include someone who declines notification access and someone using large text. Use synthetic data. Counterbalance current and proposed flows. Ask each person to explain the ₹8,923, investigate Tuesday, resolve a suspicious duplicate, find a missed UPI payment, and settle the dinner example. Record time, wrong totals, assistance and where people hesitate. A small sample finds problems and cannot establish market demand.

**Decision criteria.** For a first round of eight, aim for seven unaided completions per core task and zero incorrect totals in scripted reconciliation tests. These are proposed gates, not measured results. Check TalkBack order, large fonts, long Indian-formatted amounts, and [Android’s 48 dp touch target guidance](https://developer.android.com/guide/topics/ui/accessibility/apps) for chart controls. Offer a day list if seven accessible targets cannot fit.

**After launch.** Establish a baseline before setting growth targets. Track first correct record within 24 hours by capture choice, median review time, repeated corrections, completed linked splits, and return in week four. Measure missed payments using a consented reference set because app events alone cannot reveal missed records. Watch accidental merges, undo rate and discrepancies as guardrails. Use aggregate counts with consent, excluding raw SMS, merchant names, amounts and contact details.
