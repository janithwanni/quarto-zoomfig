--[[
zoomfig.lua — Quarto filter for interactive "zoom from a point" figures.

Turns a fenced div into a main image with clickable hotspots, where each
hotspot opens a close-up that scales out of the point's location.

Markdown API
------------
::: {.zoomfig #my-figure panel="8% 6% 86% 86%"}
![](main.png){width=1600 height=1600}

::: {.zoomfig-closeup x="34%" y="62%" label="Wombat A"}
![](closeup-a.png){width=1000 height=1000}
:::
:::

All coordinates are percentages. `panel` is the plotting panel inside the
main image (left top width height); hotspots are positioned relative to it.
If `panel` is omitted the whole image is used.

The R helper in this extension writes exactly this markdown, so most R users
will not author the fenced divs by hand.
]]

local counter = 0
local dependencies_added = false

local function esc(value)
  local s = tostring(value or "")
  s = s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
  return s
end

local function pct(value, fallback)
  if value == nil or value == "" then
    return fallback
  end
  local s = tostring(value):gsub("%s", "")
  local number = s:match("^([%d%.%-]+)%%?$")
  if not number or not tonumber(number) then
    quarto.log.warning("zoomfig: invalid percentage '" .. tostring(value) .. "'")
    return fallback
  end
  return number .. "%"
end

local function is_closeup_block(block)
  return block ~= nil and block.t == "Div" and
    (block.classes:includes("zoomfig-closeup") or block.classes:includes("zoomfig-point"))
end

-- Return the first Image node anywhere below `node`, optionally skipping
-- close-up blocks (used to find the main image).
local function first_image(node, skip_closeups)
  if node == nil then
    return nil
  end
  if node.t == "Image" then
    return node
  end
  if skip_closeups and is_closeup_block(node) then
    return nil
  end
  if node.content and type(node.content) == "table" then
    for _, child in ipairs(node.content) do
      local found = first_image(child, skip_closeups)
      if found then
        return found
      end
    end
  end
  return nil
end

local function image_alt(image)
  local alt = image.alt or image.caption
  if alt == nil then
    return ""
  end
  return pandoc.utils.stringify(alt)
end

local function dimension_attrs(image)
  local out = ""
  if image.attributes then
    if image.attributes["width"] then
      out = out .. ' width="' .. esc(image.attributes["width"]) .. '"'
    end
    if image.attributes["height"] then
      out = out .. ' height="' .. esc(image.attributes["height"]) .. '"'
    end
  end
  return out
end

local function is_html()
  if quarto ~= nil and quarto.doc ~= nil then
    return quarto.doc.is_format("html")
  end
  return FORMAT ~= nil and FORMAT:match("html") ~= nil
end

local function add_dependencies()
  if dependencies_added or quarto == nil or quarto.doc == nil then
    return
  end
  dependencies_added = true
  quarto.doc.add_html_dependency({
    name = "quarto-zoomfig",
    version = "0.1.0",
    stylesheets = { "zoomfig.css" },
    scripts = { { path = "zoomfig.js", afterBody = true } },
  })
end

local function parse_panel(attributes)
  local spec = attributes["panel"] or "0% 0% 100% 100%"
  local left, top, width, height =
    spec:match("^%s*(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s*$")
  if not left then
    quarto.log.warning("zoomfig: panel must be 'left top width height'; using the whole image")
    return "0%", "0%", "100%", "100%"
  end
  return pct(left, "0%"), pct(top, "0%"), pct(width, "100%"), pct(height, "100%")
end

local function build_figure(el)
  local main_image = first_image(el, true)
  if main_image == nil then
    quarto.log.warning("zoomfig: no main image found; leaving block unchanged")
    return nil
  end

  add_dependencies()

  local id = el.identifier
  counter = counter + 1
  if id == nil or id == "" then
    id = "zoomfig-" .. counter
  end
  id = id:gsub("[^%w_.:%-]", "-")

  local left, top, width, height = parse_panel(el.attributes)

  local main_src = main_image.src
  local main_alt = image_alt(main_image)
  local main_dims = dimension_attrs(main_image)
  local fragments = (el.attributes["fragments"] or ""):lower()
  fragments = fragments == "true" or fragments == "1" or fragments == "yes"

  local hotspots, closeups, steps = {}, {}, {}

  for _, block in ipairs(el.content) do
    local is_closeup = is_closeup_block(block)

    if is_closeup then
      local idx = #closeups
      local cx = pct(block.attributes["x"], "50%")
      local cy = pct(block.attributes["y"], "50%")
      local label = block.attributes["label"] or block.attributes["name"] or
        block.attributes["title"]
      local image = first_image(block)

      if label == nil or label == "" then
        if image ~= nil then
          label = image_alt(image)
        end
      end
      if label == nil or label == "" then
        label = "point " .. (idx + 1)
      end

      local src = block.attributes["src"]
      if src == nil and image ~= nil then
        src = image.src
      end
      local dims = image ~= nil and dimension_attrs(image) or ""
      local cid = id .. "-closeup-" .. idx

      if src ~= nil and src ~= "" then
        hotspots[#hotspots + 1] = table.concat({
          '<button type="button" class="zoomfig-hotspot"',
          ' data-idx="', idx, '"',
          ' style="left:', cx, ";top:", cy, '"',
          ' title="', esc("Zoom into " .. label), '"',
          ' aria-label="', esc("Zoom into " .. label), '"',
          ' aria-expanded="false"',
          ' aria-controls="', esc(cid), '"></button>',
        })

        closeups[#closeups + 1] = table.concat({
          '<figure class="zoomfig-closeup" id="', esc(cid), '"',
          ' data-idx="', idx, '"',
          ' aria-labelledby="', esc(cid), '-caption"',
          ' style="transform-origin:', cx, " ", cy, '">',
          '<img src="', esc(src), '" alt="', esc(label), '"', dims,
          ' decoding="async">',
          '<figcaption id="', esc(cid), '-caption">', esc(label), '</figcaption>',
          '<button type="button" class="zoomfig-close"',
          ' aria-label="', esc("Close close-up of " .. label), '">&times;</button>',
          '</figure>',
        })

        if fragments then
          steps[#steps + 1] =
            '<span class="fragment zoomfig-step" data-idx="' .. idx .. '"></span>'
        end
      end
    end
  end

  if #closeups == 0 then
    quarto.log.warning("zoomfig: no .zoomfig-closeup blocks found in #" .. id)
  end

  if fragments then
    steps[#steps + 1] = '<span class="fragment zoomfig-step" data-idx="-1"></span>'
  end

  local html = table.concat({
    '<div class="zoomfig" id="', esc(id), '" data-active="-1">',
    '<img class="zoomfig-main" src="', esc(main_src), '" alt="', esc(main_alt), '"',
    main_dims, ' decoding="async">',
    '<div class="zoomfig-panel" style="left:', left, ";top:", top,
    ";width:", width, ";height:", height, '">',
    table.concat(hotspots),
    table.concat(closeups),
    "</div>",
    table.concat(steps),
    "</div>",
  })

  return pandoc.RawBlock("html", html)
end

local function static_fallback(el)
  for _, block in ipairs(el.content) do
    local is_closeup = is_closeup_block(block)
    if not is_closeup then
      local image = first_image(block)
      if image ~= nil then
        return pandoc.Para({ image })
      end
    end
  end
  return el
end

function Div(el)
  if not el.classes:includes("zoomfig") then
    return nil
  end
  if not is_html() then
    return static_fallback(el)
  end
  local rendered = build_figure(el)
  if rendered == nil then
    return nil
  end
  return rendered
end

