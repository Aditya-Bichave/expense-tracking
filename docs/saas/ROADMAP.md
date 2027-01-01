# Roadmap: Saving, Deployment, SaaS

Everything in these lists is implemented on the branch `feat/saas-liquid-glass`.
Items marked ⚙️ need an account or a setting first, see
[ARCHITECTURE.md](ARCHITECTURE.md#setting-it-up). What is not built is listed there
under "What is still missing".

## 4 big features

1. **Savings Lab**: one place that says what is safe to spend, where money leaks and
   how the month will end.
2. **Liquid Glass**: a new look with six accents, in light and dark.
3. **Pro plans** ⚙️: checkout, trial, renewal, cancellation.
4. **Every way to sign in** ⚙️: Google, Apple, email and password, magic link, phone.

## 10 medium features

1. Safe to spend today, after bills and goals
2. Month-end forecast
3. Finder for subscriptions hidden in the history
4. What-if planner
5. Savings score
6. No-spend week challenge
7. Alerts for double charges and categories that cost more than usual
8. Recurring transactions that book themselves
9. Account deletion
10. Signed Android bundles and an iOS compile check ⚙️

## 10 small features

1. What rounding up every purchase would have saved
2. Spending of the last seven days at a glance
3. Accent picker
4. New code button for phone sign-in
5. Password reset
6. Set a new password in settings
7. Show or hide the password
8. Your plan in settings
9. "More" sheet with everything that is not in the bar
10. Warning before logout erases the device

## 10 improvements

1. Four tabs instead of seven on phones
2. Navigation rail and a readable width on large screens
3. The dashboard keeps its content while it reloads
4. Sign-in errors in plain words
5. International phone numbers in any notation
6. A lost connection no longer looks like a missing profile
7. One broken recurring rule no longer holds up the others
8. Database rules are tested in CI
9. Edge function logic is tested in CI
10. Each deploy checks that the site really serves the new build

## 10 enhancements

1. Animated home with a liquid money orb
2. Flowing backdrop that comes to rest, to save battery
3. Numbers that count up
4. Cards that enter one after another
5. Buttons that give under the finger, with a haptic tick
6. Page transitions that suit each platform
7. New typefaces for headings and text
8. Glass bars, sheets and cards that stay clear instead of blurred
9. Accents tested for contrast in light and dark
10. Animations step back when the system asks for less motion

## 30 bugs fixed

Money and data
1. Recurring transactions were never booked
2. A recurring interval of 0 booked without end
3. A rule due later today was booked only the next day
4. Rules ran past their end date, or skipped the last day
5. Editing the start of a rule that had not run yet did nothing
6. The form kept an expense category on an income rule
7. The form accepted rules without a count or end date
8. Logout erased all data on the device without a warning
9. Of two accounts with the same name, one vanished from the overview
10. Yen amounts showed cents
11. Rupees were grouped the American way

Dashboard and navigation
12. Reloading the dashboard could crash it
13. Changes during a load were lost
14. Changes to categories did not reach the dashboard
15. The chosen theme was forgotten after a restart
16. Opening some pages from a link crashed
17. The account chart rebuilt its colours and lost the selection on every update
18. "Recent activity" followed the filters of another tab (Glass themes only)

Sign-in and sessions
19. A late answer from the server could unlock a locked app
20. A lost connection after sign-in led to the profile form, which could overwrite the profile
21. A used or expired link left an endless spinner
22. A working link could still report that sign-in failed
23. After a correct code the app went to a page that does not exist
24. Refreshing the browser on the code page lost the number
25. Valid addresses such as `me+bank@shop.online` were refused
26. Phone numbers always got India's code
27. A failed logout was reported as done
28. Errors in the session stream were not handled
29. Raw technical errors were shown at sign-in
30. Release builds for Android were always signed with the debug key

## 10 SaaS features

1. Free and Pro plans
2. Monthly and yearly prices, kept in the database
3. Checkout page ⚙️
4. Free trial, one per account ⚙️
5. Discount codes ⚙️
6. Page to change or cancel the plan ⚙️
7. Plan status that follows the payment provider by itself ⚙️
8. Pro that works offline, with days of grace
9. Comparison of Free and Pro in the app
10. Deletion that also ends the plan
