# ColorField

`DanLib.UI.ColorField` is a compact, clickable color swatch with an optional text value. It displays the current color in RGB, HEX, CMYK, HSV, or HSL, and updates the displayed value whenever the color changes. The text can appear before or after the swatch, or be hidden entirely.

The component deliberately does not open a color picker. Its click callback is an empty function by default so each addon can decide whether a click opens DanLib's color mixer, a custom dialog, or performs another action.

## Quick start

```lua
local DBase = DanLib.Func

local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Color Field')
frame:Center()
frame:MakePopup()

local colorField = DBase.CreateUIColorField(frame, {
    color = Color(125, 138, 205),
    format = 'HEX',
    showText = true,
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 32
})
```

The result looks like `#7D8ACD` next to a 24-pixel color swatch. Use Garry's Mod's `LEFT` or `RIGHT` constant for `formatPosition`; lowercase strings such as `'left'` and `'right'` are also accepted.
With a fixed width, left-side text is right-aligned beside the swatch, which suits a value column but can leave unused space before it. Set `autoWidth = true` when the field sits next to other controls: the panel shrinks to the text and swatch and keeps a consistent small gap.

By default, the swatch and text font scale with the field's height. At `tall = 32`, they use a 24-pixel swatch and `danlib_font_14`; at `tall = 40`, they use a 32-pixel swatch and `danlib_font_18`. Setting `swatchSize` or `font` explicitly locks only that value.

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Scaled Color Field')
frame:Center()
frame:MakePopup()

local colorField = DBase.CreateUIColorField(frame, {
    color = Color(125, 138, 205),
    format = 'HEX',
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 40
})
```

## Color formats

Set `format` to any of the following values. Format names are case-insensitive.

| `format` | Example output | Notes |
|---|---|---|
| `RGB` | `125, 138, 205, 255` | R, G, B, alpha |
| `HEX` | `#7D8ACD` | Six-digit RGB hex; alpha is not included |
| `CMYK` | `39, 33, 0, 20` | C, M, Y, K percentages |
| `HSV` | `225, 39, 80, 255` | Hue, saturation %, value %, alpha |
| `HSL` | `225, 45, 65, 255` | Hue, saturation %, lightness %, alpha |

The text shown by the panel is cached and only recalculated when its color, format, or related display option changes.

## Examples

### Put the HEX value after the swatch

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Text After Swatch')
frame:Center()
frame:MakePopup()

local colorValue = DBase.CreateUIColorField(frame, {
    color = Color(116, 192, 160),
    format = 'HEX',
    formatPosition = RIGHT,
    showText = true,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 34
})
```

### Show the selected format name

`showFormatName` adds the format to the value, for example `HSV: 225, 39, 80, 255`.

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Format Name')
frame:Center()
frame:MakePopup()

local colorValue = DBase.CreateUIColorField(frame, {
    color = Color(125, 138, 205),
    format = 'HSV',
    showFormatName = true,
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 32
})
```

### Hide the text while keeping the swatch interactive

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Swatch Only')
frame:Center()
frame:MakePopup()

local colorValue = DBase.CreateUIColorField(frame, {
    color = Color(170, 187, 220),
    showText = false,
    swatchSize = 28,
    size = { 36, 36 },
    pos = { 10, 60 },
    click = function(panel, color, format, text)
        -- Choose this addon's own action.
    end
})
```

### Change the color and displayed format at runtime

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Change Color at Runtime')
frame:Center()
frame:MakePopup()

local colorValue = DBase.CreateUIColorField(frame, {
    color = Color(125, 138, 205),
    format = 'HEX',
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 32
})

colorValue:SetColor(Color(40, 170, 120))
colorValue:SetFormat('CMYK')

print(colorValue:GetColor()) -- Color object
print(colorValue:GetFormat()) -- CMYK
print(colorValue:GetText()) -- e.g. "76, 0, 29, 33"
```

`SetColor(color, true)` suppresses the `onChange` callback, which is useful when synchronizing the control from an external value.

### Cycle through colors and formats, and toggle the text

This example shows an enabled text label following each selected color, then lets the addon hide or show that label without changing the swatch.

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 200)
frame:SetTitle('Color Field Controls')
frame:Center()
frame:MakePopup()

local examples = {
    { color = Color(125, 138, 205), format = 'HEX' },
    { color = Color(116, 192, 160), format = 'RGB' },
    { color = Color(170, 187, 220), format = 'HSV' }
}
local exampleIndex = 0

local preview = DBase.CreateUIColorField(frame, {
    color = examples[1].color,
    format = examples[1].format,
    showText = true,
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 50 },
    tall = 32
})

DBase.CreateUIButton(frame, {
    dock_indent = { BOTTOM, 10, nil, 10, 10 },
    tall = 30,
    text = { 'Next color / format', 'danlib_font_14' },
    click = function()
        exampleIndex = exampleIndex % #examples + 1
        local example = examples[exampleIndex]
        preview:SetColor(example.color)
        preview:SetFormat(example.format)
    end
})

DBase.CreateUIButton(frame, {
    dock_indent = { BOTTOM, 10, nil, 10, 45 },
    tall = 30,
    text = { 'Toggle value text', 'danlib_font_14' },
    click = function()
        preview:SetShowText(not preview:GetShowText())
    end
})
```

### Supply click and change behavior

The library does not create a popup. Addon authors can connect the click to any UI or application logic they need:

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Click and Change Callbacks')
frame:Center()
frame:MakePopup()

local colorValue = DBase.CreateUIColorField(frame, {
    color = Color(125, 138, 205),
    format = 'HEX',
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 32,
    click = function(panel, color, format, text)
        print('Clicked:', text, format)
        -- Open a DanLib.UI.ColorMixer or a custom picker here if desired.
    end,
    onChange = function(panel, color, text, format)
        print('Color changed:', text, format)
        -- Save color to this addon's settings, for example.
    end
})
```

Left- and right-click callbacks receive `(panel, color, format, text)`. `onChange` receives `(panel, color, text, format)` and fires when the color actually changes; changing only the display format does not call it.

### Open DanLib's color mixer and mirror its selection live

This uses the existing `DanLib.UI.ColorMixer`. As the user drags a control or chooses a palette color, the field's swatch and formatted text update immediately. The field still has no built-in picker behavior; the example supplies it through `click`.

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Live Color Mixer')
frame:Center()
frame:MakePopup()

local mixerFrame

local colorField = DBase.CreateUIColorField(frame, {
    color = Color(125, 138, 205),
    format = 'HEX',
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 32,
    click = function(field, currentColor)
        if IsValid(mixerFrame) then
            mixerFrame:Remove()
        end

        mixerFrame = DBase.CreateUIFrame()
        mixerFrame:SetTitle('Color Mixer')
        mixerFrame:SetSize(384, 420)
        mixerFrame:Center()
        mixerFrame:MakePopup()

        local mixer = DanLib.CustomUtils.Create(mixerFrame, 'DanLib.UI.ColorMixer')
        mixer:Pin(nil, 10)
        mixer:SetPalette(true)
        mixer:SetAlphaBar(true)
        mixer:SetWangs(true)
        mixer.ValueChanged = function(_, selectedColor)
            field:SetColor(Color(selectedColor.r, selectedColor.g, selectedColor.b, selectedColor.a))
        end
        mixer:SetColor(currentColor)
    end
})
```

`ColorMixer.ValueChanged` supplies a plain `{ r, g, b, a }` table, while `ColorField:SetColor` expects a Garry's Mod `Color`; the conversion above bridges the two. `autoWidth = true` keeps the field compact while the formatted value changes.

### Open the confirmation color popup from a color field

`RequestColorChangesPopup` uses DanLib's built-in mixer and applies the selected color only after the user confirms. Canceling leaves the field unchanged.

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 140)
frame:SetTitle('Color Field Popup')
frame:Center()
frame:MakePopup()

local colorField = DBase.CreateUIColorField(frame, {
    color = Color(125, 138, 205),
    format = 'HEX',
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 32,
    click = function(field, currentColor)
        DBase:RequestColorChangesPopup('Choose a color', currentColor, 'Apply', function(selectedColor)
            field:SetColor(selectedColor)
        end)
    end
})
```

### Open the confirmation popup from a button

Use this pattern when the picker should be opened separately from the color field.

```lua
local DBase = DanLib.Func
local frame = DBase.CreateUIFrame()
frame:SetSize(480, 160)
frame:SetTitle('Choose an Accent Color')
frame:Center()
frame:MakePopup()

local colorField = DBase.CreateUIColorField(frame, {
    color = Color(125, 138, 205),
    format = 'HEX',
    formatPosition = LEFT,
    autoWidth = true,
    pos = { 10, 60 },
    tall = 32
})

DBase.CreateUIButton(frame, {
    pos = { 220, 60 },
    size = { 210, 32 },
    text = { 'Choose color', 'danlib_font_14' },
    click = function()
        DBase:RequestColorChangesPopup('Choose an accent color', colorField:GetColor(), 'Apply', function(selectedColor)
            colorField:SetColor(selectedColor)
        end)
    end
})
```

## Options

All options are optional.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `color` | `Color` | Red | Initial swatch color |
| `format` | `string` | `'HEX'` | Display format: `RGB`, `HEX`, `CMYK`, `HSV`, or `HSL` |
| `showText` | `boolean` | `true` | Show or hide the formatted value |
| `showFormatName` | `boolean` | `false` | Prefix the value with its format name |
| `formatPosition` | `enum` | `LEFT` | Use `LEFT` or `RIGHT`; lowercase strings are accepted too |
| `autoWidth` | `boolean` | `false` | Fit the field to its current text and swatch; updates when the color or format changes |
| `swatchSize` | `number` | Scales with `tall` (24 at 32px) | Explicit color-square size; limited by the panel height |
| `font` | `string` | Scales with `tall` (`danlib_font_14` at 32px) | Explicit font for the formatted value |
| `textColor` | `Color` | DanLib theme text color | Optional text color |
| `click` | `function` | Empty function | Left-click callback: `(panel, color, format, text)` |
| `rclick` | `function` | Empty function | Right-click callback: `(panel, color, format, text)` |
| `onChange` | `function` | None | Callback after the color changes: `(panel, color, text, format)` |
| `dock` | `table` | None | DanLib docking option, e.g. `{ TOP, 4 }` |
| `dock_indent` | `table` | None | DanLib docking margins |
| `pos` | `table` | None | Position `{ x, y }` |
| `size` | `table` | `{ 180, 32 }` | Panel size `{ width, height }` |
| `wide` / `tall` | `number` | `180` / `32` | Set one panel dimension |
| `enabled` | `boolean` | `true` | Enable or disable interaction |

If the formatted value is too long for the available width, the component shortens only its drawn label with an ellipsis. `GetText()` continues to return the complete value.
When `autoWidth` is enabled, its calculated width takes precedence over `wide` or the width in `size`; the height is unchanged.

## Methods

- `SetColor(color, suppressCallback)` / `GetColor()`
- `SetFormat(format)` / `GetFormat()`
- `GetText()` — complete formatted value
- `SetShowText(enabled)` / `GetShowText()`
- `SetShowFormatName(enabled)` / `GetShowFormatName()`
- `SetFormatPosition(LEFT | RIGHT)` / `GetFormatPosition()`
- `SetAutoWidth(enabled)` / `GetAutoWidth()`
- `SetSwatchSize(size)` / `GetSwatchSize()` — pass `nil` to resume height scaling
- `SetFont(font)` / `GetFont()` — pass `nil` to resume height scaling
- `SetTextColor(color)` / `GetTextColor()`
- `SetClickCallback(function)` / `SetRightClickCallback(function)`

The convenience factory is `DanLib.Func.CreateUIColorField(parent, options)`. The raw VGUI class is also available as `DanLib.UI.ColorField`.
