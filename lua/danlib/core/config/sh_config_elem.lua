/***
 *   @addon         DanLib
 *   @component     Config
 *   @license       MIT License
 *   @version       3.0.0
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Universal library for GMod Lua, combining all the necessary features to simplify script development. 
 *                  Avoid code duplication and speed up the creation process with this powerful and convenient library.
 */
 


-- Primary colours
-- This section defines the basic colour schemes used in the interface.
DanLib.Config.Theme = DanLib.Config.Theme or { }
DanLib.Config.Theme = {
    ['White'] = Color(255, 255, 255), -- White
    ['DarkGray'] = Color(47, 54, 64), -- Dark grey
    ['Gray'] = Color(113, 128, 147), -- Grey
    ['Red'] = Color(255, 69, 0), -- Red colour
    ['DarkRed'] = Color(181, 50, 50), -- Dark red colour
    ['LightRed'] = Color(232, 65, 24), -- Light red colour
    ['DarkBlue'] = Color(64, 115, 158), -- Dark blue colour
    ['Blue'] = Color(0, 151, 230), -- Blue colour
    ['DarkGreen1'] = Color(68, 189, 50), -- Dark green colour
    ['Green'] = Color(0, 255, 0), -- Green colour
    ['DarkGreen'] = Color(39, 174, 96), -- Dark green colour
    ['Yellow'] = Color(251, 197, 49), -- Yellow colour
    ['Gold'] = Color(201, 176, 55), -- Golden colour
    ['Silver'] = Color(180, 180, 180), -- Silver colour
    ['Bronze'] = Color(173, 138, 86), -- Bronze colour
    ['DarkOrange'] = Color(255, 140, 0), -- Dark orange colour
    ['DodgerBlue'] = Color(30, 144, 255), -- Dodger colour
}

--- Retrieves a colour from DanLib.Config.Theme by name.
-- Mirrors the DBase:Theme(key, alpha) pattern for the raw palette table.
-- @param name (string) Key in DanLib.Config.Theme, e.g. 'Red', 'Gold'.
-- @param alpha (number|nil) Optional alpha override (0–255). Creates a new Color so the palette entry itself is never mutated.
-- @return Color The requested colour, or Color(0,0,0,255) if not found.
function DanLib.Func:GetColor(name, alpha)
    local c = DanLib.Config.Theme[name]
    if (not c) then
        return Color(0, 0, 0, alpha or 255)
    end

    if alpha then
        return Color(c.r, c.g, c.b, alpha)
    end
    return c
end

-- Basic sounds
-- This section defines the sounds used in the various actions of the interface.
DanLib.Config.Sound = DanLib.Config.Sound or { }
DanLib.Config.Sound = {
    ['ClickButton'] = Sound('danlib/click2.wav'), -- Sound of a button being pressed
    ['Navigation'] = Sound('danlib/synopsis.mp3'), -- Navigation sound
    ['button-click'] = Sound('ddi/button-click.wav'), -- Button click sound
    ['button-hover'] = Sound('ddi/button-hover.wav'), -- Button pointing sound
    ['click-hover'] = Sound('ddi/click-hover.wav'), -- Click sound when pointing
    ['notifications'] = Sound('ddi/notifications.wav'), -- Notification sound
    ['error'] = Sound('ddi/error.mp3'), -- Error sound
}

-- Basic materials (icons)
-- This section contains the materials used for icons in the interface.
DanLib.Config.Materials = DanLib.Config.Materials or { }
DanLib.Config.Materials = {
    ['Module']          = '4on53Ef', -- Module icon
    ['User']            = 'iUXCfUK', -- User icon
    ['Users']           = 'TP4DSDw', -- User icon
    ['Admin']           = 'L4eqghL', -- Administrator icon
    ['Search']          = 'R4qkeG5',
    ['Close']           = 'She8xJ5',
    ['Settings']        = 'l0pYMcX',
    ['Ok']              = 'M7CgANR',
    ['Link']            = 'irIrtWn',
    ['box']             = 'Gv2bPhD',
    ['Information']     = 'Oqh2IcD',
    ['Arrow']           = 'PvPag9O',
    ['Up-Arrow']        = 'UgzEn0C',
    ['LeftArrow']       = '6kIZNbu',
    ['RightDown']       = 'LZ7kvs1',
    ['Warning']         = 'RitchEz',
    ['Loading']         = 'WodBmpe',
    ['Lock']            = 's4ninvB',
    ['AdminSetings']    = 'q19G9ag',
    ['Image']           = 'FrCS4x6',
    ['World']           = 'CfeOKK6',
    -- ['Search']          = 'SJ27tx8',
    ['Reset']           = 'Eqb2vcp',
    ['Edit']            = 'yeMohp9',
    ['Notifi']          = 'GMJq2Ps',
    ['Add']             = '1P9nWXt',
    ['Delete']          = 'Xfkr9Wh',
    ['LMouse']          = '6ALXJGo',
    ['RMouse']          = 'wteAWHK',
    ['ScrollM']         = 'JOMHB8C',
    ['gCircle']         = 'Ob63sVK',
    ['Color']           = 'WM5Z1ZJ',
    ['Error']           = 'guArjM3',
    ['Debug']           = 'oABaJ7r',
    ['Info']            = '2ozta79',
    ['Confirm']         = 'KaL0bD8',
    ['Copy']            = 'C1bpjkc',

    -- Other
    ['Blur']            = Material('pp/blurscreen'), -- blur
    ['vCircle']         = Material('vgui/circle'),

    -- predefined materials
    -- list of internal gmod mat paths
    ['pp_blur']         = Material('pp/blurscreen'),
    ['pp_blur_m']       = Material('pp/motionblur'),
    ['pp_blur_x']       = Material('pp/blurx'),
    ['pp_blur_y']       = Material('pp/blury'),
    ['pp_blur_b']       = Material('pp/bokehblur'),
    ['pp_copy']         = Material('pp/copy'),
    ['pp_add']          = Material('pp/add'),
    ['pp_sub']          = Material('pp/sub'),
    ['pp_clr_mod']      = Material('pp/colour'),
    ['alpha_grid']      = Material('gui/alpha_grid.png', 'nocull'),
    ['clr_white']       = Material('vgui/white'),
    ['circle']          = Material('vgui/circle'),
    ['grad_center']     = Material('gui/center_gradient'),
    ['grad']            = Material('gui/gradient'),
    ['grad_up']         = Material('gui/gradient_up'),
    ['grad_down']       = Material('gui/gradient_down'),
    ['grad_l']          = Material('vgui/gradient-l'),
    ['grad_r']          = Material('vgui/gradient-r'),
    ['grad_u']          = Material('vgui/gradient-u'),
    ['grad_d']          = Material('vgui/gradient-d'),

    -- predefined corners
    ['corner_8']        = Material('gui/corner8'),
    ['corner_16']       = Material('gui/corner16'),
    ['corner_32']       = Material('gui/corner32'),
    ['corner_64']       = Material('gui/corner64'),
    ['corner_512']      = Material('gui/corner512'),
}

-- Constants for message types
DANLIB_TYPE_DEBUG = 0 -- Debug type
DANLIB_TYPE_INFO = 1 -- Information type
DANLIB_TYPE_WARNING = 2 -- Warning type
DANLIB_TYPE_ERROR = 3 -- Error type
DANLIB_TYPE_ADMIN = 4 -- Administrator type
DANLIB_TYPE_USER = 5 -- User type
DANLIB_TYPE_CONFIRM = 6 -- Confirmation type
DANLIB_TYPE_NOTIFICATION = 7 -- Notification type
DANLIB_TYPE_RP = 8 -- RP type
DANLIB_TYPE_SERVER = 9 -- Server type

FORMAT_PLAYER = 0
FORMAT_WEAPON = 1
FORMAT_ENTITY = 2
FORMAT_PROP = 3
FORMAT_RAGDOLL = 4
FORMAT_CURRENCY = 5
FORMAT_COUNTRY = 6
FORMAT_AMMO = 7
FORMAT_TEAM = 8
FORMAT_USERGROUP = 9
FORMAT_STRING = 10
FORMAT_HIGHLIGHT = 11
FORMAT_ROLE = 12
FORMAT_VEHICLE = 13
FORMAT_DAMAGE = 14

-- Permissions
DanLib.BaseConfig.RanksMax = 15
DanLib.BaseConfig.Permissions = DanLib.BaseConfig.Permissions or { }
-- DanLib.BaseConfig.Permissions['EditSettings'] = 'Permission to edit the configuration.'
-- DanLib.BaseConfig.Permissions['EditRanks'] = 'Permission to edit ranks.'
-- DanLib.BaseConfig.Permissions['AdminPages'] = 'Permission to view pages for administrators.'
-- DanLib.BaseConfig.Permissions['ViewHelp'] = 'Permissions to view the page and other help items.'
-- DanLib.BaseConfig.Permissions['Tutorial'] = 'Permission to view the textbook.'

-- Initialising the key binding menu
DanLib.KEY_BIND_MENU = DanLib.KEY_BIND_MENU or { }
DanLib.KEY_BIND_MENU = {
    ['F1'] = true, -- Switching on F1
    ['F2'] = true, -- Switching on F2
    ['F3'] = true, -- Switching on F3
    ['F4'] = true, -- Switching on F4
    ['OFF'] = true, -- Deactivation of binding
}

-- Initialising the list of bound keys
DanLib.KEY_BINDS = DanLib.KEY_BINDS or { }
DanLib.KEY_BINDS = {
    -- Numbers
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9',
    -- Буквы
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
    -- Numpad keys
    'Numpad 0', 'Numpad 1', 'Numpad 2', 'Numpad 3', 'Numpad 4', 'Numpad 5', 'Numpad 6', 'Numpad 7', 'Numpad 8', 'Numpad 9', 
    'Numpad /', 'Numpad *', 'Numpad -', 'Numpad +', 'Numpad Enter', 'Numpad .',
    -- Special characters
    '(', ')', ';', "'", '`', ',', '.', '/', [[\]], '-', '=',
    -- Control keys
    'Enter', 'Space', 'Backspace', 'Tab', 'Capslock', 'Numlock', 'Escape', 'Scrolllock',
    'Insert', 'Delete', 'Home', 'End', 'Pageup', 'Pagedown', 'Break',
    'Left Shift', 'Right Shift', 'Alt', 'Right Alt', 'Left Control','Right Control', 'Left Windows', 'Right Windows',
    -- Arrow keys
    'App', 'Up', 'Left', 'Down', 'Right',
    -- Function keys
    'F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'F10', 'F11', 'F12',
    -- Mouse buttons
    'Mouse 1' --[[ Left click ]], 'Mouse 2' --[[ Right click ]], 'Mouse 3' --[[ Middle click (wheel) ]], 'Mouse 4' --[[ Additional button 1 ]], 'Mouse 5' --[[ Additional button 2 ]],
    -- Additional functions
    'Capslock Toggle', 'Numlock Toggle', 'Last', 'Count'
}

-- Initialisation of message types with relevant material
DanLib.TYPE = DanLib.TYPE or { }
DanLib.TYPE = {
    ['DEBUG'] = DanLib.Config.Materials['Debug'], -- Debugging material
    ['INFO'] = DanLib.Config.Materials['Info'], -- Material for information
    ['WARNING'] = DanLib.Config.Materials['Warning'], -- Material for warnings
    ['ERROR'] = DanLib.Config.Materials['Error'], -- Material for errors
    ['ADMIN'] = DanLib.Config.Materials['Admin'], -- Material for administrators
    ['USER'] = DanLib.Config.Materials['User '], -- Material for users
    ['CONFIRM'] = DanLib.Config.Materials['Ok'], -- Material for confirmations
    ['NOTIFICATION'] = DanLib.Config.Materials['Notifi'] -- Material for notifications
}

-- Initialising colours for message types
DanLib.TYPE_COLOR = DanLib.TYPE_COLOR or { }
DanLib.TYPE_COLOR = {
    ['DEBUG'] = DanLib.Config.Theme['LightRed'], -- Colour for debugging
    ['INFO'] = DanLib.Config.Theme['DarkBlue'], -- Colour for information
    ['WARNING'] = DanLib.Config.Theme['Gold'], -- Colour for warnings
    ['ERROR'] = DanLib.Config.Theme['Red'], -- Colour for errors
    ['ADMIN'] = DanLib.Config.Theme['DodgerBlue'], -- Colour for administrators
    ['USER'] = DanLib.Config.Theme['Bronze'], -- Colour for users
    ['CONFIRM'] = DanLib.Config.Theme['Green'], -- Colour for confirmations
    ['NOTIFICATION'] = DanLib.Config.Theme['Yellow'] -- Colour for notifications
}

-- Initialisation of entity types
DanLib.BaseConfig.EntityTypes = DanLib.BaseConfig.EntityTypes or { }
DanLib.BaseConfig.EntityTypes['ddi_npc_spawn'] = {
    -- Function for retrieving entity data
    GetDataFunc = function(entity) 
        return entity:GetNPCKeyVar() or 0 -- Returns the value of the NPC key or 0 if it does not exist
    end,
    -- Function for setting entity data
    SetDataFunc = function(entity, data) 
        return entity:SetNPCKey(data or 0) -- Sets the value of the NPC key, default is 0
    end
}

-- Initialisation of entity type functions
DanLib.BaseConfig.EntityTypesFunc = DanLib.BaseConfig.EntityTypesFunc or { }
DanLib.BaseConfig.EntityTypesFunc['default_menu'] = {
    -- Function for using the menu
    UseFunc = function(pPlayer, ent, key)
        DanLib.Net:Open('DanLib:BaseMenu')
            :UInt(key, 8)
            :Send(pPlayer)
    end
}

-- Tutorial config
-- Set Tutorials.DanLib.Enabled to false to disable the built-in guide.
-- Set Enabled = false on one course to skip only that course. Removing a
-- course is safe too: remaining courses keep their Order and event keys.
-- Each step Key is referenced by the matching UI event; edit Text freely.
DanLib.BaseConfig.Tutorials = {
    DanLib = {
        Enabled = true,
        Courses = {
            fundamentals = {
                Enabled = true,
                Order = 10,
                Title = 'DanLib basics',
                ManualAdvance = true,
                Steps = {
                    {
                        Key = 'menu_opened',
                        Text = 'The DanLib menu is open. This guide walks through its main pages. The chapter title and progress bar are shown above.'
                    },
                    {
                        Key = 'read_this_guide',
                        Text = 'Follow each instruction before changing pages. Some steps advance when you visit a page or use a control; others use the Further button. Closing the menu pauses the current chapter.'
                    },
                    {
                        Key = 'restart_the_guide',
                        Text = 'To replay the guide, open Help, choose Tutorial, and confirm the reset. The walkthrough will start again from its first chapter.'
                    },
                    {
                        Key = 'begin_the_tour',
                        Text = 'Select Further to begin. The next chapters cover the Dashboard, Chat Commands, Settings, and Help.'
                    }
                }
            },
            dashboard = {
                Enabled = true,
                Order = 20,
                Title = 'Dashboard',
                Steps = {
                    {
                        Key = 'chat_commands_opened',
                        Text = 'The Dashboard is the menu overview. A new server may have little activity to show here. Open Chat Commands in the navigation to see commands registered with DanLib.'
                    }
                }
            },
            chat_commands = {
                Enabled = true,
                Order = 30,
                Title = 'Chat Commands',
                Steps = {
                    {
                        Key = 'copy_command',
                        Text = 'This page lists registered chat commands and their descriptions. Click the copy icon beside a command to copy its name to your clipboard.'
                    },
                    {
                        Key = 'open_settings',
                        Text = 'Use the search field to filter the list. After copying a command, open Settings in the navigation to continue.'
                    },
                }
            },
            settings = {
                Enabled = true,
                Order = 50,
                Title = 'Settings',
                Steps = {
                    {
                        Key = 'open_module_details',
                        Text = 'Right-click any Settings tab to view its module information: author, SteamID64, name, installed and latest versions, and description. The latest version is refreshed automatically when Settings opens.'
                    },
                    {
                        Key = 'save_settings',
                        Text = 'Settings are grouped into tabs. Changing an option enables Save and Cancel. Save applies your changes; Cancel discards unsaved changes. Click Save after reviewing the page.'
                    },
                    {
                        Key = 'open_help',
                        Text = 'Other settings include ranks, NPCs, languages, themes, and logs. Log and webhook setup is optional. Open Help when you are ready to see documentation and support links.'
                    }
                }
            },
            help = {
                Enabled = true,
                Order = 60,
                Title = 'Help',
                ManualAdvance = true,
                NextText = 'Further',
                Steps = {
                    {
                        Key = 'review_help',
                        Text = 'Help contains links to documentation and community support. Choose Tutorial here to reset and replay the guide. Select Further when you are ready to finish.'
                    }
                }
            },
            conclusion = {
                Enabled = true,
                Order = 70,
                Title = 'Finished',
                ManualAdvance = true,
                NextText = 'Close',
                HideSkip = true,
                Steps = {
                    {
                        Key = 'menu_closed',
                        Text = 'You have reached the end of the DanLib walkthrough. Select More details to open the documentation, or choose Close to finish. You can replay the tutorial from {url:https://ddi-docs.site/}Help{/url}.'
                    }
                }
            }
        }
    }
}