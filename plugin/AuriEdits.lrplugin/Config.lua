--[[
Config.lua: lê e grava a biblioteca de câmeras, os ajustes do motor e o histórico.
Tudo passa pelo motor (comando "config"), que guarda as versões anteriores de cada câmera.
]]
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'

local Comum = require 'Comum'

local Config = {}

-- Devolve a configuração atual (tabela) ou nil, erro. catalogo = caminho do catálogo aberto.
function Config.ler(catalogo)
  return Comum.rodarMotor('config', { catalog = catalogo }, Comum.pastaTemporaria('auri-edits-config'))
end

-- Aplica as mudanças e devolve a configuração nova ou nil, erro.
-- mudancas: { cameras = {{model, enabled, notes, adjustments}}, add = {...}, restore = {...},
--             settings = {...}, resetSettings = true }
function Config.gravar(mudancas, catalogo)
  mudancas.catalog = catalogo
  return Comum.rodarMotor('config', mudancas, Comum.pastaTemporaria('auri-edits-config'))
end

-- Arquivos temporários do plugin (pastas "auri-edits-…" na pasta temporária do Lightroom).
-- Devolve { pastas = {...}, bytes = n, arquivos = n }.
function Config.temporarios()
  local base = LrPathUtils.getStandardFilePath('temp')
  local r = { pastas = {}, bytes = 0, arquivos = 0 }
  for item in LrFileUtils.directoryEntries(base) do
    local nome = LrPathUtils.leafName(item)
    if nome:find('^auri%-edits') and LrFileUtils.exists(item) == 'directory' then
      r.pastas[#r.pastas + 1] = item
      for arq in LrFileUtils.recursiveFiles(item) do
        local a = LrFileUtils.fileAttributes(arq)
        r.bytes = r.bytes + ((a and a.fileSize) or 0)
        r.arquivos = r.arquivos + 1
      end
    end
  end
  return r
end

-- Manda as pastas temporárias para o Lixo (menos a que está em uso agora).
function Config.limparTemporarios(exceto)
  local n = 0
  for _, pasta in ipairs(Config.temporarios().pastas) do
    if pasta ~= exceto and LrFileUtils.moveToTrash(pasta) then n = n + 1 end
  end
  return n
end

-- "68,7 MB"
function Config.tamanho(bytes)
  bytes = tonumber(bytes) or 0
  local function num(v, casas) return (string.format('%.' .. casas .. 'f', v):gsub('%.', ',')) end
  if bytes >= 1e9 then return num(bytes / 1e9, 1) .. ' GB' end
  if bytes >= 1e6 then return num(bytes / 1e6, 1) .. ' MB' end
  if bytes >= 1e3 then return num(bytes / 1e3, 0) .. ' KB' end
  if bytes > 0 then return bytes .. ' bytes' end
  return 'vazio'
end

-- Nome curto para mostrar ("Canon EOS R8" → "EOS R8").
function Config.nomeCurto(modelo)
  return (tostring(modelo or '?'):gsub('^Canon ', ''))
end

-- Modelos usados no casamento que não estão na biblioteca.
function Config.foraDaBiblioteca(cfg, modelos)
  local tem = {}
  for _, c in ipairs(((cfg or {}).library or {}).cameras or {}) do tem[c.model] = true end
  local fora, visto = {}, {}
  for _, m in ipairs(modelos or {}) do
    if m and m ~= '' and not tem[m] and not visto[m] then visto[m] = true; fora[#fora + 1] = m end
  end
  table.sort(fora)
  return fora
end

return Config
