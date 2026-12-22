# DanLib 4.1.0

DanLib 4.1.0 expands and refines the existing 4.0.0 framework. This release focuses on the database layer, configuration and module management, networking, localization, UI components, and internal utilities.

## Database — DDIDB 1.2.0

- Updated the bundled DDIDB library from 1.1.0 to 1.2.0.
- Added support for multiple named database connections through `DDIDB:Connect(name, config)`.
- Added connection management methods: `GetConnection`, `GetConnections`, and `Disconnect`.
- Kept the default-connection workflow available through the existing `DDIDB:Initialize(config)` API and compatibility forwarding methods.
- Added or refined per-connection state and diagnostics, including connection state, driver information, initialization tracking, and connection-specific timers.

## Configuration and module management

- Refined configuration module creation, loading, and extension workflows.
- Added or updated helpers for retrieving configuration value types, copying typed values, and processing typed network reads and writes.
- Improved support for extending registered modules and reapplying extension callbacks when module configuration is loaded.
- Updated configuration loading and related user-module initialization.

## Networking and shared utilities

- Refined the shared networking layer and its message read/write helpers.
- Updated entity, file, hook, HTTP, metatable, table, weapon, and network utility code.
- Improved supporting utility functions and time-related helpers.

## User interface and rendering

- Updated UI controls and components, including color mixer, binder, checkbox, combo box, menu, number control, text entry, tabs, pages, and sidebar.
- Refined reusable panel and custom UI component behavior.
- Updated HUD and debugging elements, command and dashboard pages, help, logs, ranks, and user setup screens.
- Improved drawing, effects, font, image, and markup utilities.
- Refined markup parsing and rendering, including link interaction and panel-bound text handling.
- Updated notification behavior and presentation.
- Refreshed the built-in tutorial, welcome screen, and menu interfaces.

## Localization and themes

- Updated the English and Russian language content.
- Refined the language system, including language file loading and extension management for registering and removing language contributions.
- Updated shared language and theme handling, as well as the default theme.

## Compatibility

- Removed the bundled `lua/danlib/core/network/sh_cami.lua` implementation.
- Addons that relied on DanLib to provide this CAMI implementation must ensure CAMI is supplied by Garry's Mod environment or by another dependency.
- Existing DDIDB callers using the default connection can continue using the legacy initialization workflow. Review integrations before adopting named connections.

---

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
