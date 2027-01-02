# Browser test cases

Every case the Playwright suite in `ci/e2e` covers. Before this list the suite
had 15 tests, and all but one only checked that a page opened.

Legend: ✅ was there before, ➕ was missing and has been added, ➖ cannot be
tested this way, with the reason.

## auth: starting, signing in and out

- ✅ A signed-in user lands on the dashboard
- ➕ A signed-in user is kept out of the login, setup, code, profile and lock pages
- ➕ Logging out asks first, and cancelling keeps everything
- ➕ Logging out erases the data, also what is on the screen, and shows the setup
- ➕ After logging out, a link to a page inside leads to the setup
- ➕ Demo mode shows example data, and can be left
- ➕ The currency chosen in the setup is used
- ➕ The login checks the email address, the password and the phone number
- ➕ The password can be shown
- ➕ A wrong password is reported
- ➕ Signing in with a password sends what was entered
- ➕ Creating an account, a magic link, a forgotten password
- ➕ A code by phone: asking for it, a wrong one, the right one
- ➕ A new password that is too short (one that is saved: see settings)
- ➖ Locking and unlocking: the E2E build starts afresh and unlocked each time
- ➖ Google and Apple: their pages are outside the app

## dashboard: the first screen and getting around

- ✅ Opens without errors, renders, leads to three tabs
- ➕ Balance, income and spending of the month
- ➕ Latest entries, and opening one
- ➕ Budgets and goals with what is left
- ➕ "See all", "On the go", "Analysis" and each quick action lead where they say
- ➕ The no-spend challenge from its lowest to its highest goal
- ➕ Every tab and every entry of the "More" menu
- ➕ Browser back and forward
- ➕ An unknown address, and links to nine kinds of things that are gone

## transactions

- ✅ The list and the quick-add page open
- ➕ All entries with account, date and amount
- ➕ Adding an expense, and an income; account and dashboard follow
- ➕ Empty form, zero, and text as an amount
- ➕ Editing title, amount, account, category and notes
- ➕ Changing the kind of an entry
- ➕ Cancelling an edit
- ➕ Deleting, and restoring from the trash; deleting for good
- ➕ Search by title, category and amount; nothing found; clearing
- ➕ Sorting by amount, category and title
- ➕ Filters by type, account and category; clearing and cancelling them
- ➕ The calendar, and the entries of a day
- ➕ Several at once: choosing and giving a category
- ➕ Confirming and changing a suggested category
- ➕ Quick add: typing, correcting, an empty amount, saving, going back, closing

## accounts

- ➕ The list with its total
- ➕ Adding one, with and without a name, of another type
- ➕ Opening and renaming one, correcting its balance
- ➕ Deleting an unused one; cancelling; one in use is kept and says why
- ➕ A new account can be chosen for an expense

## budget: budgets and categories

- ✅ The plan tab opens
- ➕ Progress of every budget
- ➕ Detail: what is spent, left, and on what; the month before; to an entry
- ➕ Adding an overall budget and one for a category
- ➕ Empty form
- ➕ Editing, deleting, and cancelling the deletion
- ➕ An expense that goes over its budget
- ➕ Categories: built-in ones of both kinds
- ➕ Adding, renaming and deleting an own category; an empty name
- ➕ An own category can be chosen for an expense

## goals

- ➕ The list with its progress
- ➕ Adding one, an empty form
- ➕ Detail with its contributions
- ➕ Logging, changing and deleting a contribution; one without an amount
- ➕ Reaching a goal
- ➕ Editing and archiving

## recurring

- ➕ The list with the next dates
- ➕ Adding an expense and an income
- ➕ Empty form
- ➕ Weekly, daily and yearly; ending after a number of times
- ➕ Pausing and resuming
- ➕ Editing the amount and how often, deleting, and cancelling the deletion
- ➖ A rule that is due books its entry: that happens at the next start, which
  brings back the example data

## reports: reports, analysis and savings

- ✅ All five reports open
- ➕ The figures of each report
- ➕ Another chart type, comparisons, other granularities
- ➕ Filters by account, category and type; clearing them
- ➕ Exporting each report
- ➕ From a report to the entries behind it
- ➕ A kind without entries
- ➕ Analysis: where it went, the month before, what Pro adds
- ➕ Savings lab, the way to Pro, the plans compared

## groups

- ✅ The list opens
- ➕ Empty list and the way to the form
- ➕ A name is required; signed-out users are told to sign in
- ➕ Creating a group stores it and sends it; another type and currency
- ➕ Members and balances; balances that cannot be loaded
- ➕ Adding, changing and deleting an expense, and its checks
- ➕ Exact amounts must add up
- ➕ Renaming a group, deleting it, cancelling the deletion
- ➕ An invite link

## settings

- ➕ Each section is there
- ➕ Every look, every palette, light and dark
- ➕ App lock: a short PIN, a right one, changing it, switching it off
- ➕ A backup, cancelled and saved; clearing everything; bringing it back
- ➕ Cloud backup, with and without an answer from the server
- ➕ Changing the password, deleting the account
- ➕ Trash, about, licences, help and legal links
- ➕ What Pro offers
- ➖ Paying for Pro: that page belongs to the payment provider

## screens: every look and size

- ➕ Every screen opens in light and dark on a phone
- ➕ Every screen opens in a wide window
