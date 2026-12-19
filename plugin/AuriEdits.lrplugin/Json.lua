--[[
Json.lua: leitura e escrita de JSON para conversar com o motor do Auri Edits.
]]

local Json = {}

-- Escrita ------------------------------------------------------------------

local escapes = { ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f',
  ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }

local function encodeString(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    return escapes[c] or string.format('\\u%04x', c:byte())
  end) .. '"'
end

local function isArray(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= 'number' or k <= 0 or k % 1 ~= 0 then return false end
    n = n + 1
  end
  for i = 1, n do if t[i] == nil then return false end end
  return n > 0
end

local function encodeValue(v, out, depth)
  local tv = type(v)
  if tv == 'nil' then
    out[#out + 1] = 'null'
  elseif tv == 'boolean' then
    out[#out + 1] = v and 'true' or 'false'
  elseif tv == 'number' then
    if v ~= v or v == math.huge or v == -math.huge then
      out[#out + 1] = 'null'
    elseif v % 1 == 0 and v > -1e15 and v < 1e15 then
      out[#out + 1] = string.format('%d', v)
    else
      out[#out + 1] = string.format('%.10g', v)
    end
  elseif tv == 'string' then
    out[#out + 1] = encodeString(v)
  elseif tv == 'table' then
    if depth > 20 then out[#out + 1] = 'null'; return end
    if isArray(v) then
      out[#out + 1] = '['
      for i = 1, #v do
        if i > 1 then out[#out + 1] = ',' end
        encodeValue(v[i], out, depth + 1)
      end
      out[#out + 1] = ']'
    else
      out[#out + 1] = '{'
      local first = true
      local keys = {}
      for k in pairs(v) do keys[#keys + 1] = tostring(k) end
      table.sort(keys)
      for _, k in ipairs(keys) do
        local item = v[k]
        if item == nil then item = v[tonumber(k)] end
        local ti = type(item)
        if ti ~= 'function' and ti ~= 'userdata' and ti ~= 'thread' then
          if not first then out[#out + 1] = ',' end
          first = false
          out[#out + 1] = encodeString(k)
          out[#out + 1] = ':'
          encodeValue(item, out, depth + 1)
        end
      end
      out[#out + 1] = '}'
    end
  else
    out[#out + 1] = 'null'
  end
end

function Json.encode(v)
  local out = {}
  encodeValue(v, out, 0)
  return table.concat(out)
end

-- Leitura ------------------------------------------------------------------

local function decodeError(str, pos, msg)
  error(string.format('JSON inválido na posição %d: %s', pos, msg), 0)
end

local function skipSpace(str, pos)
  local _, e = str:find('^[ \n\r\t]*', pos)
  return e + 1
end

local decodeValue

local function utf8char(cp)
  if cp < 0x80 then return string.char(cp)
  elseif cp < 0x800 then return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
  elseif cp < 0x10000 then
    return string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
  else
    return string.char(0xF0 + math.floor(cp / 0x40000), 0x80 + math.floor(cp / 0x1000) % 0x40,
      0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
  end
end

local function decodeString(str, pos)
  local out, i = {}, pos + 1
  while true do
    local c = str:sub(i, i)
    if c == '' then decodeError(str, i, 'texto sem fim') end
    if c == '"' then return table.concat(out), i + 1 end
    if c == '\\' then
      local n = str:sub(i + 1, i + 1)
      local map = { b = '\b', f = '\f', n = '\n', r = '\r', t = '\t', ['"'] = '"', ['\\'] = '\\', ['/'] = '/' }
      if map[n] then
        out[#out + 1] = map[n]; i = i + 2
      elseif n == 'u' then
        local cp = tonumber(str:sub(i + 2, i + 5), 16) or 63
        i = i + 6
        if cp >= 0xD800 and cp <= 0xDBFF and str:sub(i, i + 1) == '\\u' then
          local lo = tonumber(str:sub(i + 2, i + 5), 16) or 0
          cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00)
          i = i + 6
        end
        out[#out + 1] = utf8char(cp)
      else
        decodeError(str, i, 'escape inválido')
      end
    else
      local s, e = str:find('^[^"\\]+', i)
      out[#out + 1] = str:sub(s, e)
      i = e + 1
    end
  end
end

function decodeValue(str, pos)
  pos = skipSpace(str, pos)
  local c = str:sub(pos, pos)
  if c == '{' then
    local obj = {}
    pos = skipSpace(str, pos + 1)
    if str:sub(pos, pos) == '}' then return obj, pos + 1 end
    while true do
      pos = skipSpace(str, pos)
      if str:sub(pos, pos) ~= '"' then decodeError(str, pos, 'esperava chave') end
      local key
      key, pos = decodeString(str, pos)
      pos = skipSpace(str, pos)
      if str:sub(pos, pos) ~= ':' then decodeError(str, pos, 'esperava :') end
      local val
      val, pos = decodeValue(str, pos + 1)
      obj[key] = val
      pos = skipSpace(str, pos)
      local d = str:sub(pos, pos)
      if d == '}' then return obj, pos + 1 end
      if d ~= ',' then decodeError(str, pos, 'esperava , ou }') end
      pos = pos + 1
    end
  elseif c == '[' then
    local arr = {}
    pos = skipSpace(str, pos + 1)
    if str:sub(pos, pos) == ']' then return arr, pos + 1 end
    while true do
      local val
      val, pos = decodeValue(str, pos)
      arr[#arr + 1] = val
      pos = skipSpace(str, pos)
      local d = str:sub(pos, pos)
      if d == ']' then return arr, pos + 1 end
      if d ~= ',' then decodeError(str, pos, 'esperava , ou ]') end
      pos = pos + 1
    end
  elseif c == '"' then
    return decodeString(str, pos)
  elseif str:sub(pos, pos + 3) == 'true' then
    return true, pos + 4
  elseif str:sub(pos, pos + 4) == 'false' then
    return false, pos + 5
  elseif str:sub(pos, pos + 3) == 'null' then
    return nil, pos + 4
  else
    local s, e = str:find('^-?%d+%.?%d*[eE]?[-+]?%d*', pos)
    if not s then decodeError(str, pos, 'valor inesperado') end
    return tonumber(str:sub(s, e)), e + 1
  end
end

function Json.decode(str)
  local ok, v = pcall(function()
    local val = decodeValue(str, 1)
    return val
  end)
  if not ok then return nil, v end
  return v
end

return Json
