// @ts-check
const { test, expect } = require('../helpers/app');

test.describe('Budgets and categories @flow:budget', () => {
    test('the plan shows the progress of every budget', async ({ app }) => {
        await app.open('/plan');
        await app.see(
            /Overall Monthly Spending .*30% Spent: \$446\.99 Target: \$1,500\.00 \$1,053\.01 left/,
            /Dining Out .*24% Spent: \$47\.25 Target: \$200\.00/,
            /Groceries .*44% Spent: \$174\.00 Target: \$400\.00/,
        );
    });

    test('a budget with what it was spent on', async ({ app }) => {
        await app.open('/plan');
        await app.tap(/^Food Dining Out/);
        await app.see('March 2027', 'Spent: $47.25', 'TRANSACTIONS IN PERIOD (2)', 'Lunch with Friends', 'Coffee');
    });

    test('the month before', async ({ app }) => {
        await app.open('/plan');
        await app.tap(/^Food Dining Out/);
        await app.tap('Previous Month');
        await app.see('February 2027', 'Spent: $31.50', 'Dinner Takeout');
        await app.tap('Next Month');
        await app.see('March 2027', 'Spent: $47.25');
    });

    test('from a budget to an entry', async ({ app }) => {
        await app.open('/plan');
        await app.tap(/^Food Dining Out/);
        await app.tap(/^Lunch with Friends/);
        await app.see('Edit Transaction');
    });

    test('adding a budget for everything', async ({ app }) => {
        await app.open('/plan');
        await app.tapExact('Add Budget');
        await app.fill('Budget Name', 'Tight month');
        await app.fill('Target Amount', '500');
        await app.tapExact('Add Budget');
        await app.see(/Tight month .*Spent: \$446\.99 Target: \$500\.00 \$53\.01 left/);
    });

    test('adding a budget for one category', async ({ app }) => {
        await app.open('/plan/add_budget');
        await app.fill('Budget Name', 'Weekend fun');
        await app.fill('Target Amount', '120');
        await app.choose('Budget Type', 'Category Specific');
        await app.tap('Select Categories');
        await app.press(app.page.getByRole('checkbox', { name: 'Entertainment' }));
        await app.tap('CONFIRM');
        await app.tapExact('Add Budget');
        await app.see(/Weekend fun .*Spent: \$28\.00 Target: \$120\.00/);
    });

    test('an empty budget form says what is missing', async ({ app }) => {
        await app.open('/plan/add_budget');
        await app.tapExact('Add Budget');
        await app.see('Please correct the errors.', /textbox "Budget Name" \[invalid\]/);
    });

    test('editing a budget', async ({ app }) => {
        await app.open('/plan');
        await app.tap(/^Food Dining Out/);
        await app.tap('Edit Budget');
        await app.fill('Target Amount', '90');
        await app.tap('Update Budget');
        await app.see('53%', 'Target: $90.00 $42.75 left');
    });

    test('deleting a budget, after thinking twice', async ({ app }) => {
        await app.open('/plan');
        await app.tap(/^Food Dining Out/);
        await app.tap('Delete Budget');
        await app.tapExact('Cancel');
        await app.see('Spent: $47.25');
        await app.tap('Delete Budget');
        await app.tapExact('Delete');
        await app.see('Overall Monthly Spending');
        await app.gone('Dining Out');
    });

    test('an expense over the budget', async ({ app }) => {
        await app.open('/transactions/add');
        await app.fill('Title / Description', 'Wedding dinner');
        await app.fill('Amount', '300');
        await app.choose('Select Account', 'Main Checking');
        await app.tap('Select Category');
        await app.tapExact('Food');
        await app.see('button "Food"', 'Add Transaction');
        await app.tapExact('Add Transaction');
        await app.see('Wedding dinner');
        await app.go('/plan');
        await app.see(/Dining Out .*Spent: \$347\.25 Target: \$200\.00 \$147\.25 over/);
    });

    test('the built-in categories of both kinds', async ({ app }) => {
        await app.open('/plan/manage_categories');
        await app.see('Groceries', 'Transport');
        await app.press(app.page.getByRole('tab', { name: 'Income' }));
        await app.see('Salary', 'Freelance');
    });

    const addCategory = async (app, name) => {
        await app.open('/plan/manage_categories');
        await app.tap('Add Custom');
        await app.fill('Category Name', name);
        await app.tapExact('Add Category');
        await app.see('Manage Categories', name);
    };

    test('adding, renaming and deleting a category', async ({ app }) => {
        await addCategory(app, 'Plants');
        await app.tap(/^Edit/);
        await app.fill('Category Name', 'House plants');
        await app.tap('Update Category');
        await app.see('House plants');
        await app.tap(/^Delete/);
        await app.tapExact('Delete');
        await app.see('Manage Categories');
        await app.gone('House plants');
    });

    test('a category needs a name', async ({ app }) => {
        await app.open('/plan/manage_categories/add_category');
        await app.tapExact('Add Category');
        await app.see('Please correct the errors in the form.');
    });

    test('an own category can be chosen for an expense', async ({ app }) => {
        await addCategory(app, 'Plants');
        await app.go('/transactions/add');
        await app.tap('Select Category');
        await app.tapExact('Plants');
        await app.see('button "Plants"', 'Title / Description');
    });
});

test.describe('Goals @flow:goals', () => {
    const openLaptop = async (app) => {
        await app.open('/plan');
        await app.press(app.page.getByRole('tab', { name: 'Goals' }));
        await app.tap(/New Laptop/);
        await app.see('heading "New Laptop"');
    };

    test('the goals with their progress', async ({ app }) => {
        await app.open('/plan');
        await app.press(app.page.getByRole('tab', { name: 'Goals' }));
        await app.see(/New Laptop.*37%/, /Hawaii Trip Fund.*40%/);
    });

    test('adding a goal', async ({ app }) => {
        await app.open('/plan/add_goal');
        await app.fill('Goal Name', 'New bike');
        await app.fill('Target Amount', '600');
        await app.fill('Description / Notes', 'A blue one');
        await app.tapExact('Add Goal');
        await app.see('Goal added successfully!');
        await app.press(app.page.getByRole('tab', { name: 'Goals' }));
        await app.see(/New bike.*0%/, '$600.00');
    });

    test('an empty goal form says what is missing', async ({ app }) => {
        await app.open('/plan/add_goal');
        await app.tapExact('Add Goal');
        await app.see('Please correct the errors.', /textbox "Goal Name" \[invalid\]/);
    });

    test('a goal with its contributions', async ({ app }) => {
        await openLaptop(app);
        await app.see('37%', '$550.00', '$1,500.00');
    });

    // These fields have no name a screen reader could read out.
    const box = (app, index) => app.page.getByRole('textbox').nth(index);
    const contribute = async (app, amount, note) => {
        await app.tap('Log Contribution');
        await app.see('Amount Contributed');
        await app.fill(box(app, 0), amount);
        await app.fill(box(app, 1), note);
        await app.tapExact('Add');
    };

    test('a contribution is logged, changed and deleted', async ({ app }) => {
        await openLaptop(app);
        await contribute(app, '200', 'Birthday money');
        await app.see('50%', '$750.00');
        await app.tapExact('List');
        await app.see('$200.00 3/17/2027 Birthday money');
        await app.tap('Edit Contribution');
        await app.see('Amount Contributed');
        await app.fill(box(app, 0), '350');
        await app.press(app.button(/^(Update|Save)/).last());
        await app.see('60%', '$900.00');
        await app.tap('Edit Contribution');
        await app.tapExact('Delete');
        await app.see('37%', '$550.00');
    });

    test('a contribution needs an amount', async ({ app }) => {
        await openLaptop(app);
        await app.tap('Log Contribution');
        await app.tapExact('Add');
        await app.see(/textbox.*\[invalid\]/);
    });

    test('reaching a goal', async ({ app }) => {
        await openLaptop(app);
        await contribute(app, '950', 'The rest');
        await app.see('100%', '$1,500.00');
    });

    test('editing a goal', async ({ app }) => {
        await openLaptop(app);
        await app.tap('Edit Goal');
        await app.fill('Goal Name', 'Used laptop');
        await app.fill('Target Amount', '1100');
        await app.tap('Update Goal');
        await app.see('Used laptop', '50%');
    });

    test('archiving a goal', async ({ app }) => {
        await openLaptop(app);
        await app.tap('Archive Goal');
        await app.tapExact('Archive');
        await app.see('Hawaii Trip Fund');
        await app.gone('New Laptop');
        await expect(app.page.getByRole('tab', { name: 'Goals' })).toBeVisible();
    });
});
