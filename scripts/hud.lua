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

-- Recompute wrapped news layout only when the file or width changes
local function news_layout()
  local data = read_news()
  local width = text_width()
  local key = (data or '') .. '|' .. width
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

  news_cache = { key = key, items = items, height = height,
                 line_h = line_h, prefix_w = prefix_w }
  return news_cache
end

local function header_height()
  local h = 0
  for _, l in ipairs(HEADER) do h = h + math.floor(l.size * LINE_SPACING + 0.5) end
  return h
end

-- ${lua_parse hud_spacer header|news}: reserve vertical space in conky.text.
-- Used on a line whose font is size=1 so the line itself adds ~nothing.
function conky_hud_spacer(which)
  local h
  if which == 'header' then
    h = header_height()
  else
    h = news_layout().height + HR_GAP + HR_H
  end
  return '${voffset ' .. math.floor(h) .. '}'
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
