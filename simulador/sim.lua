-- Lightroom de mentira: roda a janela fora do Lightroom, com o motor de verdade.
S=os.getenv('PWD')
PL=S..'/Auri Edits/AuriEdits.lrplugin'
local io,os,realerror=io,os,error
CEN=os.getenv('CENARIO') or 'novo'
_PLUGIN={path=PL,id='com.auri.edits'}
IMG={}
function _PLUGIN:resourceId(n) local f=io.open(PL..'/'..n); assert(f,'imagem nao existe: '..n); f:close(); IMG[n]=true; return n end
-- tarefas
local tarefas,agora={},1000
local T={}
function T.startAsyncTask(fn) tarefas[#tarefas+1]={co=coroutine.create(fn),t=agora} end
function T.sleep(s) assert(coroutine.running(),'sleep fora de tarefa'); coroutine.yield(s) end
function T.yield() assert(coroutine.running(),'yield fora de tarefa'); coroutine.yield(0) end
function T.canYield() return coroutine.running()~=nil end
function T.pcall(fn,...)
  local co=coroutine.create(fn); local r={coroutine.resume(co,...)}
  while coroutine.status(co)~='dead' do coroutine.yield(r[2]); r={coroutine.resume(co)} end
  if r[1] then return unpack(r) end
  return false,r[2]
end
TEMA='claro'; MAC='pt'
function T.execute(cmd) assert(coroutine.running(),'execute fora de tarefa'); if cmd:find('AppleInterfaceStyle') then return TEMA=='escuro' and 0 or 1 end; if cmd:find('AppleLanguages') then return MAC=='pt' and 0 or 1 end; if cmd:find('"fontes"',1,true) then return 0 end; local r=os.execute(cmd); coroutine.yield(0); return r end
ERROS={}
function passar(seg)
  local fim=agora+seg
  while true do
    local prox; for _,t in ipairs(tarefas) do if not prox or t.t<prox.t then prox=t end end
    if not prox or prox.t>fim then agora=fim; return end
    agora=math.max(agora,prox.t)
    local ok,e=coroutine.resume(prox.co)
    if not ok then ERROS[#ERROS+1]=tostring(e)..'\n'..debug.traceback(prox.co); print('ERRO NA TAREFA',ERROS[#ERROS]) end
    if coroutine.status(prox.co)=='dead' then for i,t in ipairs(tarefas) do if t==prox then table.remove(tarefas,i) break end end
    else prox.t=agora+(tonumber(e) or 0)+1e-4 end
  end
end
function vivas() return #tarefas end
-- bindings
local B={}
function B.makePropertyTable()
  local d,obs={},{}
  local p={}
  return setmetatable(p,{__index=function(_,k) if k=='addObserver' then return function(_,key,fn) obs[key]=obs[key] or {}; table.insert(obs[key],fn) end end
      if k=='pairs' then return function() return pairs(d) end end
      return d[k] end,
    __newindex=function(_,k,v) if d[k]==v then return end; d[k]=v; for _,fn in ipairs(obs[k] or {}) do fn(p,k,v) end end})
end
-- view
local V={}
local FAB={}
setmetatable(FAB,{__index=function(_,tipo)
  if tipo=='control_spacing' or tipo=='label_spacing' or tipo=='dialog_spacing' then return function() return 6 end end
  local ok={view=1,row=1,column=1,static_text=1,picture=1,spacer=1,checkbox=1,push_button=1,popup_menu=1,edit_field=1,slider=1,group_box=1,scrolled_view=1}
  assert(ok[tipo],'f:'..tostring(tipo)..' nao existe')
  return function(self,t)
    assert(self==FAB,'chamou f.'..tipo..' com ponto'); assert(type(t)=='table')
    local n=0; for k in pairs(t) do if type(k)=='number' then n=n+1 end end
    for i=1,n do assert(type(t[i])=='table' and t[i].tipo,tipo..': filho '..i..' invalido: '..tostring(t[i])) end
    if tipo=='row' or tipo=='column' then assert(t.visible==nil,'visible em '..tipo) end
    t.tipo=tipo; return t
  end end})
function V.osFactory() return FAB end
function V.bind(a) if type(a)=='string' then return {ligado=true,key=a} end; assert(a.key); a.ligado=true; return a end
-- contexto
local C={}
local function ctx() local l={}; return {addCleanupHandler=function(_,f) l[#l+1]=f end,addFailureHandler=function() end,fim=function() for _,f in ipairs(l) do f() end end} end
function C.callWithContext(_,fn,...) local c=ctx(); local r={T.pcall(fn,c,...)}; c.fim(); if not r[1] then realerror(r[2],0) end; return unpack(r,2) end
function C.postAsyncTaskWithContext(n,fn) T.startAsyncTask(function() C.callWithContext(n,fn) end) end
-- dialogos
MSG={}; RESP={}; JAN=nil; NJAN=0; FRENTE=0; MODAIS={}
local D={}
function D.message(a,b,c) assert(type(a)=='string' and (b==nil or type(b)=='string'),'message'); MSG[#MSG+1]={a,b,c}; print('   [aviso] '..a..' | '..tostring(b):gsub('\n',' / ')) end
function D.confirm(a,b,ok,ca,ot) local r=table.remove(RESP,1) or 'cancel'; MSG[#MSG+1]={a,b}; print('   [pergunta] '..a..' -> '..r..' | '..tostring(b):gsub('\n',' / ')); return r end
function D.attachErrorDialogToFunctionContext() end
function D.stopModalWithResult(_,r) MODALRES=r end
function D.presentModalDialog(t) MODAIS[#MODAIS+1]=t; print('   [caixa] '..t.title); MODALRES=nil; if NOMODAL then local f=table.remove(NOMODAL,1); if f then local r=f(t); if r then return r end end end; return MODALRES or 'cancel' end
function D.presentFloatingDialog(pl,t)
  assert(pl==_PLUGIN); assert(t.blockTask==true)
  JAN={t=t,aberta=true}; NJAN=NJAN+1
  local fecha=function() if JAN.aberta then JAN.aberta=false; t.windowWillClose() end end
  JAN.fecha=fecha
  t.onShow({toFront=function() FRENTE=FRENTE+1 end,close=fecha})
  local j=JAN; while j.aberta do T.sleep(0.1) end
end
-- resto
local PSC={}
ESCOPOS={}
local function escopo(t) local s={titulo=t.title,setPortionComplete=function() end,setIndeterminate=function() end,setCaption=function() end}
  function s:isCanceled() return self.c==true end; function s:cancel() self.c=true end; function s:done() self.d=true end; ESCOPOS[#ESCOPOS+1]=s; return s end
local prefs=setmetatable({},{}); PREFS=prefs
local FU={}
local function sh(c) local p=io.popen(c); local r=p:read('*a'); p:close(); return r end
function FU.exists(p) local r=sh('if [ -d "'..p..'" ]; then echo d; elif [ -e "'..p..'" ]; then echo f; fi'); return r:match('d') and 'directory' or r:match('f') and 'file' or false end
function FU.createAllDirectories(p) os.execute('mkdir -p "'..p..'"') end
function FU.readFile(p) local f=io.open(p); if not f then return nil end; local s=f:read('*a'); f:close(); return s end
function FU.delete(p) assert(p:find(S,1,true)==1); os.execute('rm -rf "'..p..'"') end
function FU.directoryEntries(p) local l={}; for x in sh('ls -d "'..p..'"/* 2>/dev/null'):gmatch('[^\n]+') do l[#l+1]=x end; local i=0; return function() i=i+1; return l[i] end end
function FU.recursiveFiles(p) local l={}; for x in sh('find "'..p..'" -type f'):gmatch('[^\n]+') do l[#l+1]=x end; local i=0; return function() i=i+1; return l[i] end end
function FU.fileAttributes(p) return {fileSize=tonumber(sh('stat -f %z "'..p..'"'))} end
function FU.moveToTrash(p) assert(p:find(S,1,true)==1); os.execute('rm -rf "'..p..'"'); return true end
local PU={}
function PU.child(a,b) return a..'/'..b end
function PU.parent(p) return (p:match('^(.*)/[^/]+$')) end
function PU.leafName(p) return (p:match('([^/]+)$')) end
function PU.removeExtension(p) return (p:gsub('%.[^%.]+$','')) end
function PU.getStandardFilePath(k) return ({home=S..'/home',temp=S..'/tmp'})[k] end
MODALRES=nil; NOMODAL=false; rawset(_G,'x',1); MODULO='library'; ESCREVENDO=false; ATIVA=''; SUP=1
-- catalogo
package.path=''
local mods={}
function require(n) if mods[n]==nil then local f=io.open(PL..'/'..n..'.lua'); assert(f,'modulo '..n); local s=f:read('*a'); f:close(); local r=assert(loadstring(s,'@'..n..'.lua'))(); mods[n]=r==nil and true or r end; return mods[n] end
function abrirMenu(n) local f=io.open(PL..'/'..n..'.lua'); local s=f:read('*a'); f:close(); assert(loadstring(s,'@'..n..'.lua'))() end
local CAT={}
local function foto(id,d) local p={localIdentifier=id,d=d}
  function p:getDevelopSettings() assert(coroutine.running(),'catalogo fora de tarefa'); local r={}; for k,v in pairs(self.d.dev) do r[k]=v end; return r end
  function p:applyDevelopSettings(s) assert(ESCREVENDO,'gravou fora de withWriteAccess'); self.gravou=(self.gravou or 0)+1; self.ultimo=s; for k,v in pairs(s) do self.d.dev[k]=v end end
  return p end
FOTOS={}; PASTAS={}; COLS={}; SEL={}; FONTE=nil
function CAT:getPath() return S..'/cat/x.lrcat' end
function CAT:getTargetPhoto() return SEL[1] end
function CAT:getTargetPhotos() assert(coroutine.running(),'catalogo fora de tarefa'); if #SEL>0 then return SEL end; return FONTE or FOTOS end
function CAT:batchGetRawMetadata(l,ks) assert(coroutine.running(),'catalogo fora de tarefa'); local r={}; for _,p in ipairs(l) do local x={}; for _,k in ipairs(ks) do x[k]=p.d[k] end; r[p]=x end; coroutine.yield(0); return r end
CAT.batchGetFormattedMetadata=CAT.batchGetRawMetadata
function CAT:getFolderByPath(p) return PASTAS[p] end
function CAT:getChildCollections() return COLS end
local function colecao(nome) local c={nome=nome,s={}}; function c:getName() return self.nome end
  function c:getPhotos() local r={}; for _,p in ipairs(FOTOS) do if self.s[p] then r[#r+1]=p end end; return r end
  function c:addPhotos(l) assert(ESCREVENDO); for _,p in ipairs(l) do self.s[p]=true end end
  function c:removePhotos(l) assert(ESCREVENDO); for _,p in ipairs(l) do self.s[p]=nil end end
  function c:removeAllPhotos() assert(ESCREVENDO); self.s={} end
  return c end
function CAT:createCollection(n,_,ret) assert(ESCREVENDO); for _,c in ipairs(COLS) do if c.nome==n then assert(ret); return c end end; local c=colecao(n); COLS[#COLS+1]=c; return c end
function CAT:withWriteAccessDo(_,fn,o) assert(not ESCREVENDO); ESCREVENDO=true; local ok,e=pcall(fn); ESCREVENDO=false; T.sleep(0.005); if not ok then realerror(e,0) end; return 'executed' end
function CAT:setActiveSources(l) FONTE=l[1]:getPhotos(); ATIVA=l[1].nome; SEL={FONTE[1]}; avisa() end
function CAT:setSelectedPhotos(a,l) SEL={a}; for _,p in ipairs(l) do SEL[#SEL+1]=p end; avisa() end
function avisa() if JAN and JAN.aberta then JAN.t.selectionChangeObserver() end end
function novaFoto(id,d) d.dev=d.dev or {}; local p=foto(id,d); FOTOS[#FOTOS+1]=p; local dir=PU.parent(d.path)
  if not PASTAS[dir] then local l={}; PASTAS[dir]={l=l,getName=function() return PU.leafName(dir) end,getPhotos=function() return l end} end; table.insert(PASTAS[dir].l,p); return p end
RENDER={falha=0}; REDE=false; PEDIDOS=0; SITE=''; prefs.guiaVisto=true
local mod={LrTasks=T,LrBinding=B,LrView=V,LrFunctionContext=C,LrDialogs=D,LrFileUtils=FU,LrPathUtils=PU,
 LrColor=function(r,g,b) return {cor={r,g,b}} end, LrPrefs={prefsForPlugin=function() return prefs end},
 LrProgressScope=escopo, LrDate={currentTime=function() return agora end,timeToUserFormat=function() return '22/12 20:36' end,timeFromComponents=function() return 0 end,timeZone=function() return 0 end},
 LrApplication={activeCatalog=function() return CAT end}, LrApplicationView={switchToModule=function(m) MODULO=m end},
 LrShell={}, LrHttp={get=function(u) assert(coroutine.running(),'internet fora de tarefa'); PEDIDOS=PEDIDOS+1; T.sleep(0.2); if not REDE then return nil,{error=1} end; return REDE.corpo,{status=REDE.status} end,openUrlInBrowser=function(u) SITE=u end}, LrExportSession=function(t) return {renditions=function(self,o) local i=0; return function() if o.progressScope:isCanceled() then return end; i=i+1; local p=t.photosToExport[i]; if not p then return end
   return i,{photo=p,waitForRender=function() T.sleep(0.3); if RENDER.falha>0 then RENDER.falha=RENDER.falha-1; return false,'disco cheio' end; return true,S..'/render.jpg' end} end end} end}
function import(n) return assert(mod[n],'import '..n) end
setmetatable(_G,{__index=function(_,k) if k=='MODALRES' or k=='NOMODAL' then return nil end; realerror('variavel global desconhecida: '..tostring(k),2) end})
-- ajuda dos testes
function valor(b,p) if type(b)~='table' or not b.ligado then return b end; local v=p[b.key]; if b.transform then v=b.transform(v,true) end; return v end
return true
