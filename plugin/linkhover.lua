-- linkhover: rest the pointer on a link and see where it goes.
--
-- A tooltip under the link: its host, then the whole address (wrapped, up to
-- three rows, by ranma where it wraps tooltips), and the keys that act on it (leader o labels every link on the
-- screen: its label copies it, in capitals opens it; with openpath.ranma
-- loaded, ctrl+click opens the link and ctrl+right-click lists what to copy).
-- An OSC 8 link, whose text says something else than where it points, shows
-- the difference, with the address on one line: a tooltip holds three, keys
-- included.
--
-- Under WSL, with openpath.ranma loaded, a Windows path gets one too: the
-- Linux path it names (`C:\Users\me\a.rs:12` is `/mnt/c/Users/me/a.rs`,
-- line 12), and ctrl+click to open it, ctrl+right-click for the list
-- (open with Windows, show in Explorer, copy either path). Only a path that
-- exists is shown, the same ones openpath's click takes, since both ask
-- openpath's finder. `linkhover.windows_paths` turns it off.
--
-- Off a link it takes down only its own tooltip, so another plugin's on the
-- same hover (kumiko.ranma's on a card id) stays.
--
-- Needs the mouse on (the `mouse` setting, "click" or "hover"). ranma's
-- plugin API: https://github.com/masshirodev/ranma/blob/main/doc/CONFIG.md ("Tooltips").

ranma.option("linkhover.enabled", {
  type = "bool", default = true,
  name = "Link tooltips", desc = "A tooltip with where a link goes when the pointer rests on it.",
})
ranma.option("linkhover.windows_paths", {
  type = "bool", default = true,
  name = "Windows path tooltips", desc = "Under WSL, with openpath loaded, a tooltip with the Linux path a Windows path names.",
})

local WIDTH = 72

-- A ranma that wraps a tooltip's long line itself (52 cells, 48 of text)
-- takes the address whole, cut only to a few of its rows so a tracking link
-- does not fill the pane; an older one gets it wrapped here, as before.
local ROW = 48
local ranma_wraps = ranma.has and ranma.has("tooltip.wrap")

-- Whether the tooltip up is this plugin's: off a link it takes down only its
-- own, so another plugin's on the same hover (kumiko.ranma's on a card id)
-- is left standing.
local tipped = false

local function host_of(url)
  return url:match("^%a[%w+.-]*://([^/?#]+)") or url:match("^mailto:(.+)$")
end

-- By characters, not bytes: a cut inside one hands ranma invalid UTF-8,
-- which fails the whole hook.
local function wrap(s, width, max)
  local chars = {}
  for _, c in utf8.codes(s) do chars[#chars + 1] = utf8.char(c) end
  local out = {}
  local i = 1
  while i <= #chars and #out < max do
    local last = i + width - 1
    if #out == max - 1 and last < #chars then
      out[#out + 1] = table.concat(chars, "", i, last - 1) .. "…"
    else
      out[#out + 1] = table.concat(chars, "", i, math.min(last, #chars))
    end
    i = last + 1
  end
  return out
end

-- The address in at most `rows` of the tooltip's rows: one line, which
-- ranma wraps, or lines wrapped here on a ranma that does not.
local function address(s, rows)
  if not ranma_wraps then return wrap(s, WIDTH, rows) end
  return wrap(s, ROW * rows, 1)
end

-- Ctrl+click on a link is openpath's, so it is offered only when openpath is
-- loaded: its option exists then, and ranma.get refuses an unknown one.
local function keys()
  if pcall(ranma.get, "openpath.editor") then
    return { { "ctrl+click", "open" }, { "ctrl+right-click", "copy" }, { "leader o", "label all" } }
  end
  return { { "leader o", "label, copy or open" } }
end

-- openpath's Windows path finder, when openpath is loaded and takes them:
-- the tooltip offers its clicks, so without it there is nothing to offer.
-- Asked on the first hover, not at load: openpath may load after this one.
local winpath
local function windows()
  if winpath == nil then
    local ok, m = pcall(require, "openpath.winpath")
    winpath = ok and type(m) == "table" and m.wsl and m.wsl() and m or false
  end
  if not winpath or not ranma.get("linkhover.windows_paths") then return nil end
  local ok, on = pcall(ranma.get, "openpath.windows_paths")
  return ok and on and winpath or nil
end

local function windows_tip(e, p)
  local W = windows()
  if not W then return false end
  local text = p:lines(e.line, e.line)[1]
  local w = text and W.at(text, e.col)
  if not w then return false end
  local lines = address(w.path, 2)
  if w.line then lines[#lines] = lines[#lines] .. "  line " .. w.line end
  tipped = true
  ranma.tooltip({ pane = e.pane, line = e.line, col = w.col, span = w.span }, {
    title = w.kind == "dir" and "Windows folder" or "Windows path",
    lines = lines,
    keys = { { "ctrl+click", "open" }, { "ctrl+right-click", "options" } },
  })
  return true
end

ranma.on("hover", function(e)
  if not ranma.get("linkhover.enabled") then return end
  local p = ranma.pane(e.pane)
  local l = p and p:link_at(e.line, e.col)
  if not l then
    if p and windows_tip(e, p) then return end
    if tipped then tipped = false ranma.tooltip(nil) end
    return
  end
  -- The text the link is drawn as, when it is not the address itself. From
  -- ranma, not a slice of the row: columns count cells, not bytes.
  local shown = l.text or ""
  local differs = shown ~= "" and shown ~= l.url:sub(1, #shown)
  -- ranma takes three lines at most, the keys' line among them: two are
  -- left, and a "shown as" line takes one of the address's. Where ranma
  -- wraps, the address is one line of up to three rows (two beside "shown
  -- as").
  local lines = ranma_wraps and address(l.url, differs and 2 or 3) or wrap(l.url, WIDTH, differs and 1 or 2)
  if differs then
    table.insert(lines, 1, { { "shown as ", "dim" }, { shown } })
  end
  tipped = true
  ranma.tooltip({ pane = e.pane, line = l.line, col = l.col, span = l.span }, {
    title = host_of(l.url),
    lines = lines,
    keys = keys(),
  })
end)
