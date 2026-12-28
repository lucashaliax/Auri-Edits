dofile(S..'/sim.lua'); local Json=nil
function carregarFotos(cen)
  Json=require 'Json'; local f=io.open(S..'/trab.json'); local j=Json.decode(f:read('*a')); f:close()
  PORID={}
  for i,x in ipairs(j.photos) do
    local dev={WhiteBalance='As Shot'}; 
    if cen=='editado' then dev={}; for k,v in pairs(x.settings or {}) do dev[k]=v end; dev.WhiteBalance=x.whiteBalance; dev.Temperature=x.temperature; dev.Tint=x.tint end
    PORID[x.id]=novaFoto(tonumber(x.id),{path=x.path,fileName=x.name,cameraModel=x.cameraModel,cameraSerialNumber=x.cameraSerial,dateTimeOriginal=x.captureTime,
      fileFormat='RAW',isVirtualCopy=false,pickStatus=0,colorNameForLabel=(cen=='editado' and x.isAnchor) and 'blue' or 'grey',label='',dev=dev})
  end
  TRAB=j; SEL={FOTOS[1]}
end
-- navegar pela janela
local function P() return JAN.t.contents.bind_to_object end
function p() return P() end
local function visivel(n) return n.visible==nil or valor(n.visible,P())==true end
local function textos(n,out) if not visivel(n) then return out end
  if n.title and n.tipo=='static_text' and not n.mouse_down and valor(n.title,P())~=' ' then out[#out+1]=tostring(valor(n.title,P())) end
  for i=1,#n do textos(n[i],out) end; return out end
function tela() return table.concat(textos(JAN.t.contents,{}),' ¦ ') end
-- os botões da tela atual e do topo, pela lista de áreas de clique da Janela
local function achar(t)
  local z=require('Janela').zonas
  for volta=1,2 do for _,b in ipairs(z) do if (b.onde=='topo' or b.onde==p().tela or b.onde==p().pagina) and (b.nome==t or volta==2 and b.nome:find(t,1,true)==1) then return b end end end end
function tocar(t,seg) local b=achar(t); assert(b,'nao achei o botao: '..t..' em '..tela()); print('> toca '..t); b.acao(); passar(seg or 1) end
function espera(max) local a=0; while p().tela=='andamento' and a<max do passar(0.5); a=a+0.5 end end
function colecaoDe(n) local r=0; for _,c in ipairs(COLS) do if c.nome==n then r=#c:getPhotos() end end; return r end
function confere(c,m) if not c then print('FALHOU: '..m); FALHAS=(rawget(_G,'FALHAS') or 0)+1 else print('ok: '..m) end end
-- imagem da tela: HTML com o que está visível
local function hex(c) if not c then return nil end; local r=valor(c,P()).cor; return string.format('rgb(%d,%d,%d)',r[1]*255+.5,r[2]*255+.5,r[3]*255+.5) end
local function html(n) if not visivel(n) then return '' end
  local st='box-sizing:border-box;flex:none;'; if n.width then st=st..'width:'..n.width..'px;' end; if n.height then st=st..'height:'..n.height..'px;' end
  local x=''
  if n.tipo=='picture' then return '<img style="'..st..'display:block" src="Auri Edits/AuriEdits.lrplugin/'..valor(n.value,P()):gsub('%.png','@2x.png')..'">' end
  if n.tipo=='static_text' then local f=n.font or {}; if type(f)=='string' then f={size=13} end; local lh=math.floor((f.size or 13)*((f.name or ''):find('Mono') and 1.3 or 1.21)+.5)
    if not n.height then st=st..'height:'..lh*(n.height_in_lines or 1)..'px;' end
    return '<div class=t style="'..st..'font-size:'..(f.size or 13)..'px;line-height:'..lh..'px;font-weight:'..(({Medium=500,SemiBold=600})[(f.name or ''):match('(%u%l+%u?%l*)$') or ''] or 400)..((f.name or ''):find('Mono') and ';font-family:M' or '')..';color:'..(hex(n.text_color) or '#000')..';text-align:'..(n.alignment or 'left')..'">'..tostring(valor(n.title,P()))..'</div>' end
  if n.margin_left then st=st..'padding-left:'..n.margin_left..'px;' end; if n.margin_top then st=st..'padding-top:'..n.margin_top..'px;' end
  for i=1,#n do local h=html(n[i]); if n.place=='overlapping' and h~='' then h='<div style="grid-area:1/1;pointer-events:none;'..(n.width and 'max-width:'..n.width..'px' or '')..'">'..h..'</div>' end; x=x..h end
  local d=n.place=='overlapping' and 'display:grid;grid-template-columns:100%;justify-items:start;align-items:start;' or n.tipo=='row' and 'display:flex;flex-direction:row;' or 'display:flex;flex-direction:column;'
  return '<div style="'..st..d..'">'..x..'</div>' end
FOTOSHTML={}
function retrato(nome) FOTOSHTML[#FOTOSHTML+1]='<div style="display:inline-block;margin:10px;vertical-align:top"><div style="color:#111;font:12px sans-serif">'..nome..'</div><div style="width:372px;height:556px;overflow:visible;outline:1px solid red">'..html(JAN.t.contents)..'</div></div>' end
function gravarHtml(n) local f=io.open(S..'/'..n..'.html','w'); f:write('<meta charset=utf8><style>@font-face{font-family:J;src:url("Auri Edits/AuriEdits.lrplugin/fontes/InterTight.ttf");font-weight:100 900}@font-face{font-family:M;src:url("Auri Edits/AuriEdits.lrplugin/fontes/IBMPlexMono-Regular.ttf")}@font-face{font-family:M;font-weight:500;src:url("Auri Edits/AuriEdits.lrplugin/fontes/IBMPlexMono-Medium.ttf")}body{background:#ddd;margin:0;font-family:J}.t{overflow:hidden;white-space:pre-wrap}</style>'..table.concat(FOTOSHTML)); f:close() end
