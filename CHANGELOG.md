# DanLib 4.0.0

DanLib 4.0.0 is a major update across the library’s core, interface, configuration, rendering, and database systems. The work goes beyond visual changes: key parts of the framework and its user-facing tools have been expanded and reworked to make the library more capable, consistent, and reliable.

## Framework and interface

- Expanded the reusable UI toolkit with color, input, selection, and slider controls, as well as sortable panels and richer tooltips.
- Improved scrolling and context menus to handle large lists more efficiently, with support for nested menus and virtualized items.
- Added richer text rendering, including wrapped content, clickable links, and panel-bound markup.
- Refreshed built-in menus, tutorials, notifications, and administration screens.

## Configuration and data

- Reworked configuration workflows so administrators can stage multiple changes, validate values, and apply or discard changes together.
- Expanded player settings, including a personal key binding for opening the DanLib menu.
- Strengthened DDIDB with connection monitoring, automatic recovery, query queues, safer transaction handling, and clearer diagnostics.

## Rendering and maintenance

- Updated drawing utilities, color and text controls, general assistants, and interface text in English/Russian. As well as new French/German.
- Reorganized parts of the library and removed or consolidated legacy UI and helper components.

## Compatibility

Addons that rely on older slider, sidebar, model-preview, button, or formatting helpers may need updates. The snow and line panel helpers remain available through compatibility aliases.
