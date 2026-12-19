--[[
Engine.lua: encontra e chama o motor do Auri Edits (programa auri-engine).
]]
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrTasks = import 'LrTasks'

local Engine = {}

-- O motor vai dentro do plugin, na pasta bin.
local candidatos = {
  function() return LrPathUtils.child(LrPathUtils.child(_PLUGIN.path, 'bin'), 'auri-engine') end,
}

function Engine.path()
  for _, f in ipairs(candidatos) do
    local p = f()
    if p and LrFileUtils.exists(p) == 'file' then return p end
  end
  return nil
end

local function q(s) return '"' .. tostring(s):gsub('"', '\\"') .. '"' end

function Engine.supportDir()
  return LrPathUtils.child(LrPathUtils.child(LrPathUtils.getStandardFilePath('home'),
    'Library/Application Support'), 'Auri Edits')
end

-- Pasta que não pode se perder (calibração das câmeras e ajustes do motor), ao lado do plugin:
--   Lightroom Plugins/Auri Edits/AuriEdits.lrplugin
--   Lightroom Plugins/Auri Edits/Calibração
-- Se o plugin não estiver dentro de uma pasta "Auri Edits", ela é criada ao lado dele.
function Engine.pastaCalibracao()
  local pai = LrPathUtils.parent(_PLUGIN.path)
  local base = (LrPathUtils.leafName(pai) == 'Auri Edits') and pai or LrPathUtils.child(pai, 'Auri Edits')
  local pasta = LrPathUtils.child(base, 'Calibração')
  LrFileUtils.createAllDirectories(pasta)
  return pasta
end

-- Executa o motor. Devolve (ok, saída de texto).
function Engine.run(args, logPath)
  local exe = Engine.path()
  if not exe then return false, 'motor não encontrado' end
  -- Arquivo copiado de outro Mac: tira a quarentena e garante permissão de execução.
  LrTasks.execute('/bin/chmod +x ' .. q(exe) .. ' ; /usr/bin/xattr -d com.apple.quarantine ' .. q(exe) .. ' 2>/dev/null')
  local partes = { 'AURI_CONFIG_DIR=' .. q(Engine.pastaCalibracao()), q(exe) }
  for _, a in ipairs(args) do partes[#partes + 1] = q(a) end
  local cmd = table.concat(partes, ' ') .. ' > ' .. q(logPath) .. ' 2>&1'
  local status = LrTasks.execute(cmd)
  local log = LrFileUtils.readFile(logPath) or ''
  return status == 0, log
end

function Engine.version(tmpDir)
  local log = LrPathUtils.child(tmpDir or LrPathUtils.getStandardFilePath('temp'), 'auri-engine-version.txt')
  local ok, out = Engine.run({ 'version' }, log)
  if not ok then return nil end
  return (out:match('auri%-engine%s+([%w%.%-]+)'))
end

return Engine
