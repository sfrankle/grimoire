---
name: recipes
description: Use when asked to make, convert, adjust, save, find or cook a recipe, or what to cook from saved recipes.
---

# Recipes

Recipes and cooking preferences live in Notion.

## Config

Which Notion to use comes from `config.md`, in the first of these places that has one:

1. Beside this file.
2. `~/.claude/recipes/config.md`.

Its fields are shown in [config.example.md](config.example.md).
With no config, ask which Notion workspace to use, and for the recipes database and preferences page.
Offer to write the config where files can be written.
Never save to a workspace the config or the user hasn't named.

## Preferences first

Read the preferences page before making, converting or adjusting a recipe.
It holds allergies.
If you can't read it, say so and don't suggest a recipe.

Check packaged ingredients (stock, sauces, spice mixes) against the preferences, and say which labels to check.

## Cooking a saved recipe

1. Find it in the recipes database.
2. Show it as a recipe card if the app has them, with a timer on every step marked `[timer: N min]`.
3. Copy ingredients, quantities and steps exactly.
4. If it conflicts with the preferences, say so first.

## Making or converting

Apply the preferences, show the recipe, and ask whether to save it.
Save only when asked.

## Saving

Create a page in the recipes database with the headings Ingredients, Steps, Notes and Changes.
Fill the properties the database has, such as tags, serves, total minutes, source and status.
Write each timer in its step as `[timer: N min]`.

## Adjusting

Edit the saved page and add a dated line under Changes: what changed and why.
Don't create a second copy unless asked for a variant.

If a save or edit fails, say so plainly.
