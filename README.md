# <img src="docs/screenshots/v17/mark.png" width="36" alt=""> Kharchu - Expense Tracker


https://github.com/user-attachments/assets/f5c715a8-23d0-438c-a1e1-9d975d9a445e



# <img src="docs/screenshots/v17/mark.png" width="36" alt=""> Kharchu

**How much can I spend today and still hit my savings target?** Kharchu is an Android expense tracker that answers that question using your next payday, upcoming bills and recorded spending.

[Build 17 source](https://github.com/Harish10M/ExpenseAI/tree/codex/kharchu-v17) · [Release notes](docs/kharchu-v17-release-notes.txt) · [Editor preview HTML](https://github.com/Harish10M/ExpenseAI/blob/codex/kharchu-v17/docs/kharchu-edit-preview.html)

## Inside the app

| Home | Activity | Stats |
|:---:|:---:|:---:|
| ![Home showing the daily budget with and without a savings target](docs/screenshots/v17/home-light.png) | ![Activity grouped by day with search, filters and daily net totals](docs/screenshots/v17/activity-light.png) | ![Stats showing spending, income and a daily chart with the peak day highlighted](docs/screenshots/v17/stats-light.png) |

| Edit expense | Choose category | Weekly recap |
|:---:|:---:|:---:|
| ![Editing a coffee purchase with a merchant rule switch](docs/screenshots/v17/edit-dark.png) | ![Category picker with Food and Dining selected](docs/screenshots/v17/category-dark.png) | ![Weekly comparison showing the largest change in spending by category](docs/screenshots/v17/recap-dark.png) |

<details>
<summary>See Home, Activity and Stats in dark mode, and the editor and recap in light mode</summary>

| Home | Activity | Stats |
|:---:|:---:|:---:|
| ![Home showing the daily budget with and without a savings target](docs/screenshots/v17/home-dark.png) | ![Activity grouped by day with search, filters and daily net totals](docs/screenshots/v17/activity-dark.png) | ![Stats showing spending, income and a daily chart with the peak day highlighted](docs/screenshots/v17/stats-dark.png) |

| Edit expense | Choose category | Weekly recap |
|:---:|:---:|:---:|
| ![Editing a coffee purchase with a merchant rule switch](docs/screenshots/v17/edit-light.png) | ![Category picker with Food and Dining selected](docs/screenshots/v17/category-light.png) | ![Weekly comparison showing the largest change in spending by category](docs/screenshots/v17/recap-light.png) |

</details>

These screenshots show the Flutter UI from **1.0.0 (17)** with sample transactions. Select an image to see it at full size.

## From payday to payday

In the example above, the cycle runs from 25 November through 24 December. Of the ₹20,000 budget, ₹8,316 has been spent. That leaves **₹11,684 for five days**.

| Plan | Available to spend | Daily budget |
|---|---:|---:|
| Spend the remaining budget | ₹11,684 | ₹2,336.80 |
| Set aside ₹4,600 | ₹7,084 | **₹1,416.80** |

Set your own reset date and savings target on Home. Use **Try a purchase** to see how an expense would change your daily budget before recording it. Kharchu never moves money.

## What’s new in build 17

Open a payment in **Activity** to edit it. The amount sits on a softly animated card, with the description, category, date and notes grouped below. **Save changes** stays in reach while you scroll.

- Tap **Category** to open the picker. A check marks the current selection.
- Turn on **Remember this category** to apply it to future payments with the same merchant name on this device. Manage rules in Settings.
- Switch between light and dark mode in the editor without losing your edits or changing the rest of the app. The wave and entrance animations respect reduced motion.

## Track and review payments

- **Capture expenses.** Enter expenses or income manually, scan a receipt, or grant notification access to record supported bank and UPI payments. You can also review an SMS import before saving it.
- **Review transactions.** Search by merchant, category or note. Type `>500` to find amounts over 500, then filter by date, source, type or review status. Confirm or correct uncertain payments and undo a review decision.
- **Split bills and record refunds.** Divide a payment equally, enter custom shares or assign receipt items. Keep the original payment and count only your share toward spending.
- **Explore Stats.** Compare income and spending by calendar month or pay cycle. Drag across the chart to inspect each day. Open the daily list or select a category to see the underlying transactions in Activity.
- **Check the weekly recap.** Compare the same weekdays across two weeks, see which category changed most and optionally request an AI explanation.

## Plan ahead and keep your records

- Set category limits, track recurring bills and subscriptions, skip an occurrence or restore it later. Follow savings goals and record contributions.
- Add an Android home screen widget or turn on daily reminders. Export all transactions as CSV or share a monthly PDF report.
- Hide amounts on Home, Activity and Stats. Protect the app with a PIN or biometrics.
- Keep recording expenses offline. Kharchu stores the ledger in an encrypted local database and retries pending changes when you reconnect. After the initial sync, it fetches recent changes and periodically checks the full history.

<details>
<summary>Watch the earlier Android demo</summary>

https://github.com/user-attachments/assets/e8d62d20-45ad-4156-82d3-c3e4b744c511

</details>

## Development

The repository retains its original **ExpenseAI** name. The screenshots and release notes above correspond to [the build 17 branch](https://github.com/Harish10M/ExpenseAI/tree/codex/kharchu-v17). To run that version with a configured Flutter and Android toolchain, start from the repository root.

```sh
git switch codex/kharchu-v17
flutter pub get
flutter test
flutter run
```

| Directory | Contents |
|---|---|
| [lib](lib/) | Flutter screens, Provider state, budgeting logic and encrypted local storage |
| [android](android/) | Android notification capture, widgets and signing configuration |
| [supabase](supabase/) | Database migrations, access policies and the AI gateway |
| [test](test/) | Widget, sync, business logic and backend tests |

Supabase handles authentication and sync. Firebase supports Android distribution. See the [architecture overview](docs/ExpenseAI-HLD.md), [Firebase setup](FIREBASE_SETUP.md) and [release checklist](docs/Stage-1-Release-Checklist.md).

## License

[MIT](LICENSE)

