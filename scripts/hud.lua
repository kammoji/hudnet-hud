-- HUDNET // clickable layer
-- Draws the header links and the word-wrapped Yle headlines with Cairo,
-- remembers their hit boxes, and opens the URL in the default browser on
-- left click (via xdg-open). conky.text reserves the vertical space for
-- these blocks with ${lua_parse hud_spacer header|news}.

require 'cairo'
pcall(require, 'cairo_xlib') -- separate module in newer conky builds

local NEWS_FILE = '/tmp/yle_headlines.tsv'

local COLOR = 0xE0E0E0
local HOVER = 0xFFB000
local SHADE_COLOR, SHADE = 0x000000, 1 -- conky default_shade_color / offset

-- Font sizes in px (roughly match the Xft point sizes used in conky.text)
local HEADER = {
  { text = 'HUDNET // CORE',     font = 'Chakra Petch', size = 28 },
  { text = 'github.com/kammoji/hudnet-hud', font = 'Chakra Petch', size = 13, url = 'https://github.com/kammoji/hudnet-hud' },
  { text = 'Powered by Conky',   font = 'Chakra Petch', size = 13, url = 'https://github.com/brndnmtthws/conky' },
}
local NEWS_FONT, NEWS_SIZE = 'DejaVu Sans Mono', 13
local LINE_SPACING = 1.25
local ITEM_GAP = 4
local HR_H, HR_GAP = 3, 6

local LOGO_FILE = (os.getenv('HOME') or '') .. '/.cache/hudnet-hud/yle-logo.png'
local LOGO_URL = 'https://yle.fi/uutiset'
local LOGO_SIZE, LOGO_GAP = 30, 6
local logo = { surf = nil, w = 0, h = 0, next_try = 0 }

local hovered = nil   -- url currently under the pointer
local boxes = {}      -- { {x1,y1,x2,y2,url}, ... } in window coordinates
local news_cache = { key = nil, items = {}, height = 0 }

local function set_rgb(cr, hex)
  cairo_set_source_rgba(cr, ((hex >> 16) & 0xFF) / 255, ((hex >> 8) & 0xFF) / 255, (hex & 0xFF) / 255, 1)
end

local function set_font(cr, face, size)
  cairo_select_font_face(cr, face, CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD)
  cairo_set_font_size(cr, size)
end

local extents = cairo_text_extents_t:create()
local function text_w(cr, s)
  cairo_text_extents(cr, s, extents)
  return extents.x_advance
end

local function text_width()
  if conky_window and conky_window.text_width and conky_window.text_width > 0 then
    return conky_window.text_width
  end
  return 240
end

local function read_news()
  local f = io.open(NEWS_FILE, 'r')
  if not f then return nil end
  local data = f:read('*a')
  f:close()
  return data
end

-- Greedy word wrap. Splits only at ASCII whitespace, so multi-byte UTF-8
-- characters (ä, ö, å ...) are never cut in half.
local function wrap(cr, text, first_w, rest_w)
  local lines, cur = {}, ''
  for word in text:gmatch('%S+') do
    local try = (cur == '') and word or (cur .. ' ' .. word)
    local maxw = (#lines == 0) and first_w or rest_w
    if cur ~= '' and text_w(cr, try) > maxw then
      lines[#lines + 1] = cur
      cur = word
    else
      cur = try
    end
  end
  if cur ~= '' then lines[#lines + 1] = cur end
  return lines
end

-- Yle logo: fetched from yle.fi into a local cache by fetch_yle.py (the
-- trademark is not bundled in the repo). Missing file = no logo, no space.
local function get_logo()
  if logo.surf then return logo end
  if os.time() < logo.next_try then return nil end
  logo.next_try = os.time() + 30
  local f = io.open(LOGO_FILE, 'rb')
  if not f then return nil end
  f:close()
  local s = cairo_image_surface_create_from_png(LOGO_FILE)
  if cairo_surface_status(s) ~= CAIRO_STATUS_SUCCESS then
    cairo_surface_destroy(s)
    return nil
  end
  logo.surf = s
  logo.w = cairo_image_surface_get_width(s)
  logo.h = cairo_image_surface_get_height(s)
  return logo
end

-- Recompute wrapped news layout only when the file, width or logo changes
local function news_layout()
  local data = read_news()
  local width = text_width()
  local lg = get_logo()
  local key = (data or '') .. '|' .. width .. '|' .. (lg and 'logo' or '')
  if key == news_cache.key then return news_cache end

  local surf = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 1, 1)
  local cr = cairo_create(surf)
  set_font(cr, NEWS_FONT, NEWS_SIZE)
  local prefix_w = text_w(cr, '> ')
  local line_h = math.floor(NEWS_SIZE * LINE_SPACING + 0.5)

  local items, height = {}, 0
  if data and data:find('%S') then
    for line in data:gmatch('[^\n]+') do
      local title, url = line:match('^([^\t]*)\t?(.*)$')
      if title and title:find('%S') then
        local lines = wrap(cr, title, width - prefix_w, width - prefix_w)
        items[#items + 1] = { lines = lines, url = url }
        height = height + #lines * line_h + ITEM_GAP
      end
    end
  else
    items[1] = { lines = { 'POLLING FEED...' }, url = '' }
    height = line_h + ITEM_GAP
  end
  cairo_destroy(cr)
  cairo_surface_destroy(surf)
  if lg then height = height + LOGO_SIZE + LOGO_GAP end

  news_cache = { key = key, items = items, height = height,
                 line_h = line_h, prefix_w = prefix_w, logo = lg }
  return news_cache
end

local function header_height()
  local h = 0
  for _, l in ipairs(HEADER) do h = h + math.floor(l.size * LINE_SPACING + 0.5) end
  return h
end

-- Per-core meters: label, percentage and bar per core, two columns per row.
local CORE_PT = 9
local CORE_FONT = '${font Chakra Petch:size=' .. CORE_PT .. ':bold}'
local CORE_COL_W = 125                       -- second column starts here
local CORE_PCT_X, CORE_BAR_X, CORE_BAR_W = 26, 62, 52  -- offsets within a column
local CORE_BAR_H, CORE_ROW_GAP = 6, 3

local core_count = nil
local function count_cores()
  if core_count then return core_count end
  local n = 0
  local f = io.open('/proc/stat', 'r')
  if f then
    for line in f:lines() do
      if line:match('^cpu%d+ ') then n = n + 1 end
    end
    f:close()
  end
  core_count = math.max(n, 1)
  return core_count
end

local function core_cell(i, x)
  local c = 'cpu' .. i
  return string.format(
    '${goto %d}${if_match ${cpu %s} >= 90}${color3}${else}${color1}${endif}C%d' ..
    '${goto %d}${cpu %s}%%${goto %d}${cpubar %s %d,%d}',
    x, c, i, x + CORE_PCT_X, c, x + CORE_BAR_X, c, CORE_BAR_H, CORE_BAR_W)
end

-- ${lua_parse hud_cores}: conky text for all cores. Rows are separated by
-- standalone ${voffset} lines (a voffset on a font-switching line is not
-- counted in the window height in conky 1.19).
function conky_hud_cores()
  local n = count_cores()
  local rows = {}
  for i = 1, n, 2 do
    local row = CORE_FONT .. core_cell(i, 0)
    if i + 1 <= n then row = row .. core_cell(i + 1, CORE_COL_W) end
    rows[#rows + 1] = row .. '${color1}${font}'
  end
  return table.concat(rows, '\n${voffset ' .. CORE_ROW_GAP .. '}\n')
end

-- conky 1.19 counts a line that switches from the (tiny) default font to a
-- bigger one, and ends with ${font}, as ascent + descent of the big font in
-- the window height, but only advances by its ascent when drawing. So the
-- window is taller than what conky draws by the sum of those descents, which
-- would show up as empty space above the bottom-anchored news block.
-- Compute that overcount from conky.text and subtract it from the news
-- reservation. (Assumes every line ends with ${font}, as the template does.)
local XFT_DPI = 96
local slack_cache = nil
local function font_descent(pt)
  local surf = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 1, 1)
  local cr = cairo_create(surf)
  local fe = cairo_font_extents_t:create()
  set_font(cr, 'Chakra Petch', pt * XFT_DPI / 72)
  cairo_font_extents(cr, fe)
  local d = math.floor(fe.descent + 0.5)
  cairo_destroy(cr)
  cairo_surface_destroy(surf)
  return d
end

local function layout_slack()
  if slack_cache then return slack_cache end
  local s = 0
  local f = conky_config and io.open(conky_config, 'r')
  if f then
    local text = f:read('*a'):match('conky%.text%s*=%s*%[%[(.-)%]%]') or ''
    f:close()
    for line in (text .. '\n'):gmatch('([^\n]*)\n') do
      local maxpt = 0
      for pt in line:gmatch('%${font [^}]-size=(%d+)') do
        maxpt = math.max(maxpt, tonumber(pt))
      end
      if maxpt > 1 then s = s + font_descent(maxpt) end
      if line:find('hud_cores', 1, true) then
        s = s + math.ceil(count_cores() / 2) * font_descent(CORE_PT)
      end
    end
  end
  slack_cache = s
  return s
end

-- ${lua_parse hud_spacer header|news}: reserve vertical space in conky.text.
-- Used on its own line (the default font is tiny, so the line adds ~nothing).
function conky_hud_spacer(which)
  local h
  if which == 'header' then
    h = header_height()
  else
    h = news_layout().height + HR_GAP + HR_H - layout_slack()
  end
  return '${voffset ' .. math.max(0, math.floor(h)) .. '}'
end

-- Match conky's default draw_shades: a black copy offset by SHADE px
local function fill_rect(cr, x, y, w, h, hex)
  set_rgb(cr, SHADE_COLOR)
  cairo_rectangle(cr, x + SHADE, y + SHADE, w, h)
  cairo_fill(cr)
  set_rgb(cr, hex)
  cairo_rectangle(cr, x, y, w, h)
  cairo_fill(cr)
end

local function draw_text(cr, s, x, baseline, url)
  local active = url and url ~= '' and url == hovered
  set_rgb(cr, SHADE_COLOR)
  cairo_move_to(cr, x + SHADE, baseline + SHADE)
  cairo_show_text(cr, s)
  set_rgb(cr, active and HOVER or COLOR)
  cairo_move_to(cr, x, baseline)
  cairo_show_text(cr, s)
  if active then
    fill_rect(cr, x, baseline + 2, text_w(cr, s), 1, HOVER)
  end
end

function conky_hud_draw()
  if conky_window == nil then return end
  local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable,
                                       conky_window.visual, conky_window.width, conky_window.height)
  local cr = cairo_create(cs)

  local x0 = conky_window.text_start_x
  local width = text_width()
  local new_boxes = {}

  -- Header (top of the text area)
  local y = conky_window.text_start_y
  for _, l in ipairs(HEADER) do
    set_font(cr, l.font, l.size)
    local lh = math.floor(l.size * LINE_SPACING + 0.5)
    local w = text_w(cr, l.text)
    local x = x0 + (width - w) / 2
    draw_text(cr, l.text, x, y + l.size, l.url)
    if l.url then
      new_boxes[#new_boxes + 1] = { x, y, x + w, y + lh, l.url }
    end
    y = y + lh
  end

  -- News (anchored to the bottom of the text area), then closing rule
  local news = news_layout()
  local bottom = conky_window.text_start_y + conky_window.text_height
  y = bottom - news.height - HR_GAP - HR_H
  if news.logo then
    local lg = news.logo
    local lx = x0 + (width - LOGO_SIZE) / 2
    local sx, sy = LOGO_SIZE / lg.w, LOGO_SIZE / lg.h
    cairo_save(cr)
    cairo_translate(cr, lx, y)
    cairo_scale(cr, sx, sy)
    set_rgb(cr, SHADE_COLOR)  -- drop shadow in the logo's own shape
    cairo_mask_surface(cr, lg.surf, SHADE / sx, SHADE / sy)
    cairo_set_source_surface(cr, lg.surf, 0, 0)
    cairo_paint(cr)
    cairo_restore(cr)
    if hovered == LOGO_URL then
      fill_rect(cr, lx, y + LOGO_SIZE + 2, LOGO_SIZE, 1, HOVER)
    end
    new_boxes[#new_boxes + 1] = { lx, y, lx + LOGO_SIZE, y + LOGO_SIZE, LOGO_URL }
    y = y + LOGO_SIZE + LOGO_GAP
  end
  set_font(cr, NEWS_FONT, NEWS_SIZE)
  for _, item in ipairs(news.items) do
    local top = y
    for i, s in ipairs(item.lines) do
      local baseline = y + NEWS_SIZE
      if i == 1 then draw_text(cr, '> ', x0, baseline, item.url) end
      draw_text(cr, s, x0 + news.prefix_w, baseline, item.url)
      y = y + news.line_h
    end
    if item.url ~= '' then
      new_boxes[#new_boxes + 1] = { x0, top, x0 + width, y, item.url }
    end
    y = y + ITEM_GAP
  end
  fill_rect(cr, x0, bottom - HR_H - SHADE, width, HR_H, COLOR)

  boxes = new_boxes
  cairo_destroy(cr)
  cairo_surface_destroy(cs)
end

local function shell_quote(s)
  return "'" .. (s:gsub("'", "'\\''")) .. "'"
end

local function open_url(url)
  if not url:match('^https?://[%w%-%._~:/%?#%[%]@!%$&%(%)%*%+,;=%%]+$') then return end
  os.execute('xdg-open ' .. shell_quote(url) .. ' >/dev/null 2>&1 &')
end

local function hit(x, y)
  for _, b in ipairs(boxes) do
    if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then return b[5] end
  end
  return nil
end

function conky_hud_mouse(ev)
  -- conky 1.19 reports the button as a number (1 = left); newer builds use 'left'
  if ev.type == 'button_down' and (ev.button == 1 or ev.button == 'left') then
    local url = hit(ev.x, ev.y)
    if url then
      open_url(url)
      return true
    end
  elseif ev.type == 'mouse_move' then
    hovered = hit(ev.x, ev.y)
  elseif ev.type == 'mouse_leave' then
    hovered = nil
  end
  return false
end
