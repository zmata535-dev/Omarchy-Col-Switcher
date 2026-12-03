# Omarchy-Col-Switcher

A standalone Omarchy shell service that shows the bottom app indicator for open
applications across workspaces. Click an app to focus its window, right-click
for Focus and Close window actions, and double-click to launch another instance
when its desktop entry supports launching.

Install this directory as `~/.config/omarchy/plugins/omarchy-col-switcher` and
add `{ "id": "omarchy-col-switcher" }` to the `plugins` array in
`~/.config/omarchy/shell.json`.

Column Control forwards Dim-It's bar-gray state to this service so the
indicator follows the shell bar's disabled appearance.
