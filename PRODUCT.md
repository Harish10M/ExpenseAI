# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users

Kharchu primarily serves students, recent graduates, and employees who are early in their financial lives. They need an approachable way to understand where their money goes, coordinate shared expenses, and save toward planned purchases.

## Product Purpose

Kharchu helps users track spending automatically, manage shared expenses, and create savings goals for future purchases. Success means users can understand their current financial position with minimal manual effort and make practical progress toward goals.

## Positioning

Automatic transaction tracking is the product's anchor. ExpenseAI combines that low-effort record of spending with shared-expense management and goal planning in one Android app. AI coaching is an emerging capability rather than the primary product promise.

## Operating Context

Users may check the app throughout the month to review automatically captured transactions, understand spending patterns, settle shared costs, and monitor purchase goals. The current implementation uses Indian rupees and includes banking-SMS transaction parsing.

## Capabilities and Constraints

- Android only for now, implemented in Flutter.
- Automatic money and expense tracking is the primary capability.
- Shared-expense management is a core capability.
- Users can create financial goals for planned purchases.
- AI coaching exists but is still new and should not dominate the product hierarchy.
- The current visual interface may be fully overhauled; existing product behavior and factual content should be preserved unless separately approved.
- A future iOS release, delivery deadline, and product-specific privacy policy remain open decisions.

## Brand Commitments

The confirmed product name is Kharchu. The Kharchu mark is a folded violet K on a black launcher and splash background. Use assets/icon/kharchu_mark.png for the in-app mark.

## Evidence on Hand

- Existing Flutter application code under `lib/`.
- Current screenshots under `assets/screenshots/`.
- Existing app icon and banner under `assets/`.
- Implemented flows for expenses, budgets, goals, shared expenses, analytics, coaching, authentication, settings, and financial reports.
- No user research, usability findings, testimonials, or outcome benchmarks were provided; future design work must not fabricate them.

## Product Principles

1. Make financial awareness effortless: automatic tracking should remove repetitive manual work.
2. Prioritize clarity over financial complexity: users early in their financial lives should immediately understand what matters and what to do next.
3. Turn tracking into progress: spending information should connect to shared obligations and purchase goals.
4. Keep AI supportive and transparent: coaching should explain its reasoning and never pretend to know more than the available financial data supports.
5. Protect user control: consequential financial actions should be understandable, reversible where possible, and never manipulated through urgency or shame.

## Accessibility & Inclusion

No product-specific accessibility standard was confirmed. The redesign should establish an explicit baseline before implementation; WCAG 2.2 AA-equivalent mobile accessibility is the recommended open decision.
