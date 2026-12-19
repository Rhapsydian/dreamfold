-- Writes the bundled fallback textures that end every registry chain (Data/Assets.lua).
-- Run from the repository root:  Tools\lua\lua5.1.exe Tools\make_fallbacks.lua
--
--   Fallback.tga  16x16 magenta/black checker: a resolved miss is obvious on screen
--   Solid.tga     8x8 white: tinted with SetVertexColor, stands in for frame art
--   Grip.tga      16x16 resize grip for the main window
--   Snow.tga      64x64 driving snow on a Blizzard's tiles
--   Ring.tga      64x64 unit ring for grid portraits
-- (GridSoftDark.tga is not generated: it's the M0 probe's soft grid, copied as is.)
--
-- Uncompressed 32-bit TGA, origin top-left; WoW loads these from an add-on folder.
-- New media files need a full client restart before WoW sees them (M0).

local OUT = "Dreamfold/Media/Textures/"

local function u16(n) return string.char(n % 256, math.floor(n / 256) % 256) end

local function writeTGA(name, w, h, pixel)
  local f = assert(io.open(OUT .. name, "wb"))
  -- id length, no colormap, type 2 (truecolor), colormap spec, x/y origin, size, 32 bpp,
  -- descriptor 0x28 = 8 alpha bits + top-left origin
  f:write(string.char(0, 0, 2), string.rep("\0", 5), u16(0), u16(0), u16(w), u16(h), string.char(32, 0x28))
  for y = 0, h - 1 do
    local row = {}
    for x = 0, w - 1 do
      local r, g, b, a = pixel(x, y)
      row[#row + 1] = string.char(b, g, r, a) -- TGA stores BGRA
    end
    f:write(table.concat(row))
  end
  f:close()
  print("wrote " .. OUT .. name)
end

writeTGA("Fallback.tga", 16, 16, function(x, y)
  if (math.floor(x / 4) + math.floor(y / 4)) % 2 == 0 then return 255, 0, 255, 255 end
  return 0, 0, 0, 255
end)

writeTGA("Solid.tga", 8, 8, function() return 255, 255, 255, 255 end)

-- Unit ring (D67 unit layer): a white anti-aliased ring, tinted red / green / gold in code.
writeTGA("Ring.tga", 64, 64, function(x, y)
  local d = math.sqrt((x - 31.5) ^ 2 + (y - 31.5) ^ 2)
  local a = math.max(0, math.min(1, math.min(31.5 - d, d - 26.5) + 0.5))
  return 255, 255, 255, math.floor(a * 255 + 0.5)
end)

-- Inverted circle mask (session 15): opaque outside a circle touching the edges, clear inside,
-- anti-aliased. Masks the floor patches that round off the hero's live model (UI/GridRenderer.lua).
writeTGA("CircleOut.tga", 64, 64, function(x, y)
  local d = math.sqrt((x - 31.5) ^ 2 + (y - 31.5) ^ 2)
  local a = math.max(0, math.min(1, d - 31.5 + 0.5))
  return 255, 255, 255, math.floor(a * 255 + 0.5)
end)

-- Driving snow (session 25): slanted white streaks over a pale veil, on a Blizzard's tiles. It
-- repeats from tile to tile.
writeTGA("Snow.tga", 64, 64, function(x, y)
  local across, along = (x + y) % 16, (x - y + 8 * math.floor((x + y) / 16)) % 32
  local a = math.max(0, 1 - math.abs(across - 2.5) / 2.5) * (along < 18 and 1 or 0)
  return 240, 249, 255, math.floor(46 + a * 130 + 0.5)
end)

-- Resize grip: diagonal stripes in the bottom-right triangle (no Classic grip art was verified in M0).
writeTGA("Grip.tga", 16, 16, function(x, y)
  local d = x + y
  if d >= 15 and d % 5 < 2 then return 230, 200, 140, 220 end
  return 0, 0, 0, 0
end)
