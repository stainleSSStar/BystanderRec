function optbox(name) for _,w in ipairs(FRAMES) do if w.label and vis(w) and w.scripts.OnClick and (w.label.text or ""):find(name,1,true) then w.scripts.OnClick(w) return w end end error("brak opcji "..name) end
local function eq(a,b,m) if a~=b and not(type(a)=='number' and type(b)=='number' and math.abs(a-b)<1e-6) then error((m or "").." oczekiwano "..tostring(b).." jest "..tostring(a),2) end end
UNITS={player={"P1","Ja","PRIEST"},pet=nil,party1={"P2","Lowca","HUNTER"},partypet1={"PET2","Wilk"},party2={"P3","Szaman","SHAMAN"}}
PARTY=2
fire("ADDON_LOADED","BystanderRec") fire("PLAYER_ENTERING_WORLD")
local ns=NS; local ME,GR,PETF,MOB=0x511,0x512,0x1112,0xa48
step(1); eq(CLEARS,1,"czyszczenie po wejsciu")
-- obcy gracze i doty nie zaczynaja walki
log("SPELL_DAMAGE","X9","Obcy",0x548,"M1","Boss",MOB,1,"Frostbolt",16,999,0,16,0,0,0,nil) assert(not ns.InFight())
log("SPELL_PERIODIC_DAMAGE","P1","Ja",ME,"M1","Boss",MOB,1,"SWP",32,50,0,32,0,0,0,nil) assert(not ns.InFight())
log("SPELL_SUMMON","P3","Szaman",GR,"TOT","Totem",0x2112,1,"Fire Elemental Totem",4)
log("SPELL_SUMMON","TOT","Totem",0x2112,"ELE","Zywiolak",0x2112,2,"Elem",4)
BUFFS["party1Power Word: Shield"]="player"
COMBAT.player=1
log("SWING_DAMAGE","P2","Lowca",GR,"M1","Boss",MOB,1000,0,1,0,0,0,1) assert(ns.InFight())
log("SWING_DAMAGE","PET2","Wilk",PETF,"M1","Boss",MOB,500,0,1,0,0,0,nil)
log("SPELL_DAMAGE","ELE","Zywiolak",0x2112,"M2","Add",MOB,3,"Fire Blast",4,300,0,4,0,0,0,nil)
log("SPELL_MISSED","P2","Lowca",GR,"M1","Boss",MOB,5,"Shot",1,"MISS")
step(2)
log("SPELL_PERIODIC_DAMAGE","P1","Ja",ME,"M1","Boss",MOB,1,"SWP",32,50,0,32,0,0,0,nil)
log("SPELL_HEAL","P1","Ja",ME,"P2","Lowca",GR,48071,"Flash Heal",2,1000,400,0,1)
-- tarcza sprzed walki, pelne pochloniecie; potem pekniecie z aura zdjeta przed ciosem
log("SWING_MISSED","M1","Boss",MOB,"P2","Lowca",GR,"ABSORB",700)
log("SPELL_AURA_REMOVED","P1","Ja",ME,"P2","Lowca",GR,48066,"Power Word: Shield",2,"BUFF")
log("SWING_DAMAGE","M1","Boss",MOB,"P2","Lowca",GR,250,0,1,0,0,300,nil)
step(1)
log("SWING_DAMAGE","M1","Boss",MOB,"P2","Lowca",GR,100,0,1,0,0,999,nil) -- brak tarczy: bez przypisania
log("SPELL_INTERRUPT","P3","Szaman",GR,"M1","Boss",MOB,57994,"Wind Shear",8,47809,"Shadow Bolt",32)
log("SPELL_DISPEL","P1","Ja",ME,"P2","Lowca",GR,988,"Dispel",2,47864,"Curse",32,"DEBUFF")
log("ENVIRONMENTAL_DAMAGE",nil,nil,0x80000000,"P2","Lowca",GR,"FALLING",77,0,1,0,0,0,nil)
log("SWING_DAMAGE","P2","Lowca",GR,"P1","Ja",ME,5,0,1,0,0,0,nil) -- friendly fire nie liczy sie do dmg
log("UNIT_DIED",nil,nil,0x80000000,"P2","Lowca",GR)
log("PARTY_KILL","P1","Ja",ME,"M1","Boss",MOB) log("SPELL_AURA_APPLIED_DOSE","P1","Ja",ME,"M1","Boss",MOB,1,"x",1,"BUFF",2)
step(1) assert(ns.InFight())
COMBAT.player=nil; step(4) assert(not ns.InFight(),"koniec walki")
local s=ns.char.history[1]
eq(s.name,"Boss"); eq(s.time,3,"czas")
eq(s.players.P2.damage,1500); eq(s.players.P2.dmg["Wilk: Auto-atak"].total,500); eq(s.players.P2.dmg.Shot.miss,1)
eq(s.players.P3.damage,300,"totem->zywiolak"); eq(s.players.P1.damage,50)
eq(s.players.P1.heal,600+700+300); eq(s.players.P1.absorb,1000); eq(s.players.P1.over,400)
eq(s.players.P2.taken,427); eq(s.players.P2.deaths,1); eq(#s.players.P2.log[1].log,4)
eq(s.players.P3.interrupts,1); eq(s.players.P1.dispels,1); assert(not s.players.X9)
eq(ns.char.total.damage,1850); eq(s.players.P2.class,"HUNTER")
-- naprawa loga: log milczy
step(6) local c,n=CLEARS,ns.fixCount
COMBAT.player=1 fire("UNIT_SPELLCAST_SUCCEEDED","player","x") step(2)
eq(CLEARS,c+1,"zaciecie") eq(ns.fixCount,n+1)
-- log dziala: bez interwencji
for i=1,20 do fire("UNIT_COMBAT","player","WOUND") log("SWING_DAMAGE","P1","Ja",ME,"M3","Szczur",MOB,10,0,1,0,0,0,nil) step(0.5) end
eq(ns.fixCount,n+1,"falszywy alarm")
fire("UNIT_SPELLCAST_SUCCEEDED","target","x") step(2) eq(ns.fixCount,n+1,"obcy unit")
ns.db.fix=false fire("UNIT_COMBAT","player") step(2) eq(ns.fixCount,n+1,"wylaczona") ns.db.fix=true
COMBAT.player=nil step(5) eq(#ns.char.history,2) eq(ns.char.history[1].name,"Szczur") eq(ns.char.total.time,3+ns.char.history[1].time)
-- rajd + boss
RAID=25 for i=1,25 do UNITS["raid"..i]={"R"..i,"Gracz"..i,"MAGE"} end fire("RAID_ROSTER_UPDATE")
UNITS.boss1={"B","Sindragosa"} COMBAT.raid7=1
for i=1,25 do log("SPELL_DAMAGE","R"..i,"Gracz"..i,0x514,"A","Smiec",MOB,1,"Fireball",4,i*1000,0,4,0,0,0,nil) end step(1)
eq(ns.GetCurrent().name,"Sindragosa") assert(ns.GetCurrent().boss)

-- UI
local function eachBar(f) for _,x in ipairs(FRAMES) do if x.sb and vis(x) and x.row then f(x) end end end
local function drain() local n=#SENT local g=0 while true do local b=#SENT step(0.35) if #SENT==b then break end assert(#SENT-b<=2,"za szybko") end return #SENT-n end
local function ui()
 for _,k in ipairs{"damage","dps","targets","friendly","taken","heal","hps","absorb","over","healed","deaths","int","dis","cc","res","power","dot","hot","active"} do
  ns.db.mode=k ns.Refresh=nil ns.win.scripts.OnMouseWheel(ns.win,0)
  local first eachBar(function(b) if b~=ns.win.totalBar then first=first or b b.scripts.OnEnter(b) b.scripts.OnLeave(b) end end)
  ns.Report("RAID",10) drain()
  if first then
   local seg=first.row first.scripts.OnClick(first,"LeftButton") local d=BystanderRecDetail assert(d.shown)
   for _,r in ipairs(d.topRows) do if r.shown then r.scripts.OnClick(r) end end
   d.scripts.OnMouseWheel(d,-1) d.scripts.OnMouseWheel(d,-50) d.scripts.OnMouseWheel(d,99)
   ns.Report("SAY",10,nil,true) assert(drain()>=2)
   first.scripts.OnClick(first,"RightButton") assert(BystanderRecMenu.shown) BystanderRecMenu:Hide()
  end
 end ns.db.mode="damage" end
ui() for i=1,40 do ns.win.scripts.OnMouseWheel(ns.win,-1) end
COMBAT.raid7=nil UNITS.boss1=nil step(5) eq(ns.char.history[1].name,"Sindragosa") ui()

-- REGRESJE
-- statystyki trafien
COMBAT.raid1=1
local function hit(amt,crit,gl) log("SWING_DAMAGE","R1","Gracz1",0x514,"T","Kukla",MOB,amt,0,1,0,0,0,crit,gl) end
hit(100) hit(300) hit(900,1) hit(50,nil,1) log("SWING_MISSED","R1","Gracz1",0x514,"T","Kukla",MOB,"DODGE")
local k=ns.GetCurrent().players.R1.dmg["Auto-atak"].kinds
eq(k.hit.n,2) eq(k.hit.min,100) eq(k.hit.max,300) eq(k.hit.total,400) eq(k.crit.n,1) eq(k.glance.n,1) eq(k.DODGE.n,1)
eq(ns.GetCurrent().players.R1.active,0,"aktywnosc nie startuje od 3.5 s")
step(1) hit(1) eq(ns.GetCurrent().players.R1.active,1)
-- klasa nieznana na starcie walki uzupelnia sie pozniej; nazwa "Nieznany" tez
UNITS.raid2=nil fire("RAID_ROSTER_UPDATE")
local gp=GetPlayerInfoByGUID GetPlayerInfoByGUID=function() end
log("SWING_DAMAGE","NEW","Nieznany",0x514,"T","Kukla",MOB,5,0,1,0,0,0,nil) eq(ns.GetCurrent().players.NEW.class,nil)
UNITS.raid2={"NEW","Nowy","ROGUE"} fire("RAID_ROSTER_UPDATE")
log("SWING_DAMAGE","NEW","Nowy",0x514,"T","Kukla",MOB,5,0,1,0,0,0,nil)
eq(ns.GetCurrent().players.NEW.class,"ROGUE") eq(ns.GetCurrent().players.NEW.name,"Nowy") GetPlayerInfoByGUID=gp
-- kontrola umyslu: w trakcie liczy sie wlascicielowi, po niej mob jest zwyklym celem
UNITS.raidpet3={"MC","Kultysta"} fire("UNIT_PET","raid3")
log("SWING_DAMAGE","MC","Kultysta",0x1114,"T","Kukla",MOB,40,0,1,0,0,0,nil) eq(ns.GetCurrent().players.R3.damage,40)
UNITS.raidpet3=nil fire("UNIT_PET","raid3")
log("SWING_DAMAGE","R1","Gracz1",0x514,"MC","Kultysta",MOB,70,0,1,0,0,0,nil) eq(ns.GetCurrent().players.R1.targets.Kultysta,70,"mob po MC")
log("SWING_DAMAGE","MC","Kultysta",MOB,"R1","Gracz1",0x514,33,0,1,0,0,0,nil) eq(ns.GetCurrent().players.R1.taken,33) eq(ns.GetCurrent().players.R3.damage,40)
-- pet gracza, ktory wyszedl z rajdu
UNITS.raidpet4={"PX","Wilk"} fire("UNIT_PET") UNITS.raidpet4=nil UNITS.raid4=nil fire("RAID_ROSTER_UPDATE")
log("SWING_DAMAGE","PX","Wilk",0x1118,"T","Kukla",MOB,40,0,1,0,0,0,nil) assert(not ns.GetCurrent().players.R4)
-- ktos utknal w walce: segment i tak sie konczy
assert(ns.InFight()) step(25) assert(ns.InFight()) step(8) assert(not ns.InFight(),"utkniecie w walce") COMBAT.raid1=nil
-- nadmiar / same chybienia / zero obrazen nie psuja okna
-- raport: pole bitwy, brak podwojnego wysylania, szept
local function press(tip) for _,b in ipairs(ns.win.header.kids) do if b.scripts.OnEnter then b.scripts.OnEnter(b) if TIPTEXT==tip then b.scripts.OnClick(b) return end end end error("brak przycisku "..tip) end

local function rl() local o={} for _,r in ipairs(BystanderRecReport.rows) do if r.shown then o[r.text.text]=r end end return o end
local function sel() local s,n=nil,0 for _,r in ipairs(BystanderRecReport.rows) do if r.shown and r.dot.shown then s=r.text.text n=n+1 end end assert(n<=1) return s end
local W=function() return BystanderRecReport end
local function go() W().send.scripts.OnClick(W().send) end
local oldG=IsInGuild IsInGuild=function() end RAID=0 PARTY=0 press("Raport na czat") assert(W().shown) eq(sel(),"Mow (say)") assert(not rl().Gildia and not rl().Oficerowie and not rl().Rajd)
W():Hide() IsInGuild=oldG RAID=25 PARTY=4 CHANNELS={1,"General - Dalaran",4,"global"} press("Raport na czat") eq(sel(),"Rajd","domyslnie rajd")
local l=rl() assert(l.Oficerowie and l.Gildia and l.Grupa and l["1. General - Dalaran"] and l["4. global"])
-- suwak
W().slider:SetValue(3.02) eq(ns.db.reportCount,3)
-- oficerowie
l.Oficerowie.scripts.OnClick(l.Oficerowie) eq(sel(),"Oficerowie") ns.db.mode="damage" go() assert(not W().shown) local n=drain() assert(n>=2 and n<=4) assert(SENT[#SENT]:find("^OFFICER:"))
-- kanal wlasny: zapamietany po nazwie, choc numer sie zmienil
press("Raport na czat") eq(sel(),"Oficerowie") l=rl() l["4. global"].scripts.OnClick(l["4. global"]) CHANNELS={2,"global"} fire("CHANNEL_UI_UPDATE") eq(sel(),"2. global")
local sc=SendChatMessage local lastT SendChatMessage=function(a,b,c,d) lastT=d sc(a,b,c,d) end go() drain() assert(SENT[#SENT]:find("^CHANNEL:")) eq(lastT,2)
-- kanal zniknal przy otwartym oknie: nic nie jest zaznaczone i nic nie wychodzi
press("Raport na czat") eq(sel(),"2. global") CHANNELS={} fire("CHANNEL_UI_UPDATE") eq(sel(),nil) go() assert(W().shown) eq(drain(),0) W():Hide()
-- szept po nicku: pusty nie wychodzi; spacje usuniete; Enter wysyla
press("Raport na czat") eq(sel(),"Rajd") l=rl() local wr=l["Szept (nick wpisz nizej)"] wr.scripts.OnClick(wr) assert(FOCUS==W().name) go() assert(W().shown) eq(drain(),0)
W().name:SetText(" Kole ga ") W().name.scripts.OnEnterPressed(W().name) assert(not W().shown and not FOCUS) drain() assert(SENT[#SENT]:find("^WHISPER:")) eq(lastT,"Kolega") eq(ns.db.reportName,"Kolega")
-- nieistniejacy nick przerywa wysylanie, cudzy blad nie
W():Hide() ns.db.reportCount=25 press("Raport na czat") go() local b=#SENT step(0.1) eq(#SENT,b+1) fire("CHAT_MSG_SYSTEM","No player named 'Inny' is currently playing.") step(0.35) eq(#SENT,b+2) fire("CHAT_MSG_SYSTEM","No player named 'kolega' is currently playing.") eq(drain(),0)
-- szept do celu: utrata celu nie zmienia kanalu
press("Raport na czat") l=rl() l["Szept do celu: (brak)"].scripts.OnClick(l["Szept do celu: (brak)"]) go() assert(W().shown) eq(drain(),0)
UnitIsPlayer=function() return 1 end UnitIsFriend=UnitIsPlayer UNITS.target={"Q","Druh"} fire("PLAYER_TARGET_CHANGED") eq(sel(),"Szept do celu: Druh")
UnitIsPlayer=function() end fire("PLAYER_TARGET_CHANGED") eq(sel(),"Szept do celu: (brak)") UnitIsPlayer=UnitIsFriend fire("PLAYER_TARGET_CHANGED") go() drain() eq(lastT,"Druh")
-- pole bitwy
INSTTYPE="pvp" press("Raport na czat") l=rl() assert(l["Pole bitwy"] and not l.Rajd and not l.Grupa) l["Pole bitwy"].scripts.OnClick(l["Pole bitwy"]) go() 
ns.Report("SAY",5) assert(CHAT[#CHAT]:find("poprzedni raport")) drain() assert(SENT[#SENT]:find("^BATTLEGROUND:")) INSTTYPE="none"
-- tytul idzie za trybem; reset zamyka okno
SlashCmdList.BYSTANDERREC("raport") assert(W().shown) press("Nastepny tryb") assert(W().title.text:find("DPS")) press("Poprzedni tryb") W():Hide()
SendChatMessage=sc UnitIsPlayer=function() end UNITS.target=nil ns.db.reportCount=10
-- dane testowe: tylko jeden zestaw, znika przy wylogowaniu
for _,m in ipairs{"","","help","status","napraw","pozycja","test","test"} do SlashCmdList.BYSTANDERREC(m) end
local nt=0 for _,s in ipairs(ns.char.history) do if s.test then nt=nt+1 end end eq(nt,1) ui()
-- raport otwarty z okna szczegolow
do ns.db.mode="damage" ns.win.scripts.OnMouseWheel(ns.win,99) local f eachBar(function(b) f=f or b end) local who=f.row.label f.scripts.OnClick(f,"LeftButton")
for _,b in ipairs(BystanderRecDetail.header.kids) do if b.scripts.OnEnter then b.scripts.OnEnter(b) if TIPTEXT=="Raport na czat" then b.scripts.OnClick(b) end end end
assert(BystanderRecReport.title.text:find(who,1,true)) local b=#SENT BystanderRecReport.rows[1].scripts.OnClick(BystanderRecReport.rows[1]) BystanderRecReport.send.scripts.OnClick(BystanderRecReport.send) drain()
assert(SENT[b+1]:find("^SAY:BystanderRec: Obrazenia %- "..who)) assert(SENT[b+2]:find("Auto%-atak")) end
-- strzalki trybow zataczaja kolo
ns.db.mode="damage" press("Poprzedni tryb") eq(ns.db.mode,"active") press("Nastepny tryb") eq(ns.db.mode,"damage")
-- instancja -> pytanie o reset
assert(ns.askWin.shown and ns.askWin.why.text=="Nowy rajd") ns.askWin.no.scripts.OnClick() ns.char.kept=nil INST={"Icecrown Citadel","raid"} INSTTYPE="raid" fire("PLAYER_ENTERING_WORLD") step(2.5) assert(not ns.askWin.shown) step(9) assert(ns.askWin.shown,"brak danych jednego gracza nie moze zablokowac pytania") assert(ns.askWin.why.text:find("Icecrown")) ns.askWin.no.scripts.OnClick() assert(not ns.askWin.shown) INST={"Northrend","none"} INSTTYPE="none"
-- kazda pozycja kazdego menu
for _,b in ipairs(ns.win.header.kids) do if b.scripts.OnClick then b.scripts.OnClick(b) local m=BystanderRecMenu
 if m.shown then local n=#m.items for i=1,n do if m.items[i].shown then b.scripts.OnClick(b) m.items[i].scripts.OnClick(m.items[i]) end end end m:Hide() end end drain()
-- rozne rozmiary okna
for _,h in ipairs{74,100,300,700} do ns.win:SetHeight(h) ns.win.scripts.OnSizeChanged(ns.win) end
-- reset w trakcie walki i z otwartymi szczegolami
COMBAT.raid1=1 hit(10) hit(10) ns.OpenReport(false) ns.Reset() step(1) assert(not BystanderRecReport.shown) assert(not BystanderRecDetail.shown) hit(10) eq(ns.char.total.damage,10) COMBAT.raid1=nil step(5)
SlashCmdList.BYSTANDERREC("test") fire("PLAYER_LOGOUT") for _,s in ipairs(ns.char.history) do assert(not s.test) end
-- zapis musi dac sie zserializowac: same proste typy, bez cykli
local depth={} local function chk(v) local ty=type(v) if ty=="table" then assert(not depth[v],"cykl") depth[v]=1 for a,b in pairs(v) do chk(a) chk(b) end depth[v]=nil else assert(ty=="number" or ty=="string" or ty=="boolean",ty) if ty=="number" then assert(v==v and v<1e300) end end end
chk(BystanderRecCharDB) chk(BystanderRecDB)
-- PETY: razem / osobno
ns.db.mergePets=true ns.Reset() COMBAT.raid1=1 UNITS.raidpet1={"PP","Wilk"} fire("UNIT_PET")
hit(100) log("SWING_DAMAGE","PP","Wilk",0x1114,"T","Kukla",MOB,60,0,1,0,0,0,nil) log("SWING_DAMAGE","PP","Wilk",0x1114,"U","Inny",MOB,15,0,1,0,0,0,nil)
log("SPELL_MISSED","PP","Wilk",0x1114,"T","Kukla",MOB,3,"Bite",1,"DODGE") log("SPELL_HEAL","PP","Wilk",0x1114,"PP","Wilk",0x1114,4,"Lick",1,30,10,0,nil)
local function lab() ns.win.scripts.OnMouseWheel(ns.win,0) local o={} eachBar(function(b) o[b.row.label]=b.row.value o[#o+1]=b end) return o end
local function open(l,name) for _,b in ipairs(l) do if b.row.label==name then b.scripts.OnEnter(b) b.scripts.OnClick(b,"LeftButton") end end local o={} for _,r in ipairs(BystanderRecDetail.topRows) do if r.shown then o[r.row.label]=r.row.value o[#o+1]=r end end return o end
ns.db.mode="damage" local l=lab() eq(#l,1) eq(l.Gracz1,175) local d=open(l,"Gracz1") eq(d["Auto-atak"],100) eq(d["Wilk: Auto-atak"],75)
ns.OpenConfig(1) optbox("Dolicz pety")
eq(ns.db.mergePets,false) assert(not BystanderRecDetail.shown)
l=lab() eq(#l,2) eq(l.Gracz1,100) eq(l["Wilk (Gracz1)"],75)
d=open(l,"Gracz1") eq(#d,1) eq(d["Auto-atak"],100) d=open(l,"Wilk (Gracz1)") eq(#d,2) eq(d["Wilk: Auto-atak"],75) eq(d["Wilk: Bite"],0)
ns.db.mode="heal" l=lab() eq(#l,1) eq(l["Wilk (Gracz1)"],20)
ns.db.mode="targets" l=lab() eq(l.Kukla,160) d=open(l,"Kukla") eq(d.Gracz1,100) eq(d["Wilk (Gracz1)"],60)
ns.db.mode="damage" ns.Report("RAID",5) drain() local ok for i=#SENT-3,#SENT do ok=ok or SENT[i]:find("Wilk (Gracz1)  75",1,true) end assert(ok,"raport")
-- stary zapis bez pola pets
for _,p in pairs(ns.char.total.players) do p.pets=nil for _,l in ipairs{p.dmg,p.hl} do for _,x in pairs(l) do x.pet=nil end end end ns.Upgrade() ns.ScanRoster() press("Wybor walki") BystanderRecMenu.items[2].scripts.OnClick(BystanderRecMenu.items[2]) ui()
log("SWING_DAMAGE","PP","Wilk",0x1114,"T","Kukla",MOB,60,0,1,0,0,0,nil) ui() ns.db.mode="damage" UNITS.raidpet1=nil COMBAT.raid1=nil step(5)
-- losowy szum: 60k zdarzen, zadnego bledu, spojnosc sum
math.randomseed(7) local evs={"SWING_DAMAGE","SPELL_DAMAGE","SPELL_PERIODIC_DAMAGE","SPELL_HEAL","SPELL_MISSED","SWING_MISSED","SPELL_AURA_APPLIED","SPELL_AURA_REMOVED","SPELL_SUMMON","UNIT_DIED","SPELL_INTERRUPT","SPELL_DISPEL","ENVIRONMENTAL_DAMAGE","SPELL_CAST_START","RANGE_DAMAGE"}
ns.Reset() ns.db.askReset=false COMBAT.raid1=1 local R=math.random
local t0=os.clock()
for i=1,60000 do local e=evs[R(#evs)] local a,b=R(40),R(40) local function u(x) if x<=25 then return "R"..x,"Gracz"..x,0x514 elseif x<=30 then return "S"..x,"Pet"..x,0x2114 elseif x==31 then return nil,nil,0x80000000 end return "M"..x,"Mob"..x,MOB end
 local sg,sn,sf=u(a) local dg,dn,df=u(b) local am=R(9000)
 if e=="SWING_DAMAGE" then log(e,sg,sn,sf,dg,dn,df,am,0,1,nil,nil,R(3)==1 and 200 or nil,R(3)==1 and 1 or nil)
 elseif e=="SWING_MISSED" then log(e,sg,sn,sf,dg,dn,df,R(2)==1 and "ABSORB" or "DODGE",R(2)==1 and 300 or nil)
 elseif e=="ENVIRONMENTAL_DAMAGE" then log(e,nil,nil,0x80000000,dg,dn,df,"LAVA",am,0,4)
 elseif e=="SPELL_MISSED" then log(e,sg,sn,sf,dg,dn,df,R(9),"Czar"..R(9),4,"RESIST")
 elseif e=="SPELL_HEAL" then log(e,sg,sn,sf,dg,dn,df,R(9),"Lek"..R(9),2,am,R(am),0,nil)
 elseif e=="SPELL_INTERRUPT" or e=="SPELL_DISPEL" then log(e,sg,sn,sf,dg,dn,df,1,"Kick",1,R(5),"Cos"..R(5),1)
 elseif e:find("AURA") then log(e,sg,sn,sf,dg,dn,df,48066,"Power Word: Shield",2,"BUFF")
 else log(e,sg,sn,sf,dg,dn,df,R(9),"Czar"..R(9),4,am,0,4,nil,nil,R(4)==1 and 99 or nil,R(3)==1 and 1 or nil) end
 if i%300==0 then step(0.25) end end
local el=os.clock()-t0
for _,s in ipairs{ns.GetCurrent(),ns.char.total} do local D,H=0,0 for _,p in pairs(s.players) do if p.kind=="self" or p.kind=="group" then D=D+p.damage H=H+p.heal end
 local a,b,c=0,0,0 for _,x in pairs(p.dmg) do a=a+x.total local kt=0 for _,q in pairs(x.kinds) do kt=kt+(q.total or 0) end eq(kt,x.total,"rodzaje") end for _,x in pairs(p.hl) do b=b+x.total end for _,x in pairs(p.targets) do c=c+x end
 local pd,ps=0,0 for _,q in pairs(p.pets) do pd=pd+q.damage local qt=0 for _,x in pairs(q.targets) do qt=qt+x end eq(qt,q.damage) end for _,x in pairs(p.dmg) do if x.pet then ps=ps+x.total end end eq(pd,ps,'pety') PETSUM=PETSUM+pd eq(a,p.damage) eq(c,p.damage) eq(b,p.heal) end eq(D,s.damage) eq(H,s.heal) end assert(PETSUM>0) ns.db.mergePets=false ui() ns.db.mergePets=true ui()
chk(BystanderRecCharDB) COMBAT.raid1=nil step(5) chk(BystanderRecCharDB)

-- == 1.4: PYTANIE O CZYSZCZENIE
RAID=0 UNITS={player={"P1","Ja","PRIEST"}} for a in pairs(COMBAT) do COMBAT[a]=nil end
local A=function() return ns.askWin end
local function team(...) for i=1,4 do UNITS["party"..i]=nil end local n=select("#",...) for i=1,n do local x=select(i,...) UNITS["party"..i]={"G"..x,x,"MAGE"} end PARTY=n fire("PARTY_MEMBERS_CHANGED") end
local function go2(name,kind,mode) INST={name or "Northrend",kind or "none"} INSTTYPE=kind or "none" fire("PLAYER_ENTERING_WORLD") fire("ZONE_CHANGED_NEW_AREA") step(2.5) end
local function fight(sec,amt) COMBAT.player=1 log("SWING_DAMAGE","P1","Ja",ME,"M1","Troll",MOB,amt or 100,0,1,0,0,0,nil) step(sec or 1) log("SWING_DAMAGE","P1","Ja",ME,"M1","Troll",MOB,amt or 100,0,1,0,0,0,nil) COMBAT.player=nil step(4) assert(not ns.InFight()) end
local function shut() if A().shown then A().no.scripts.OnClick() end end
shut() ns.Reset() ns.char.mates,ns.char.instance,ns.char.inside,ns.char.kept=nil,nil,nil,nil
team("Ala","Ola","Ela","Iza") go2("Utgarde Keep","party") assert(not A().shown,"nie ma czego czyscic") fight() eq(ns.char.total.damage,200)
-- smierc i powrot, /reload: to samo miejsce i ci sami ludzie
go2() GHOST=1 go2("Utgarde Keep","party") GHOST=false step(6) assert(not A().shown,"powrot po zwloki") go2("Utgarde Keep","party") assert(not A().shown)
-- BLAD Z 1.3: ten sam loch, inna druzyna
go2() team() step(2) assert(not A().shown,"samo wyjscie z grupy") team("Jan","Piotr","Pawel","Adam") go2("Utgarde Keep","party") assert(A().shown,"nowa druzyna") assert(A().why.text:find("Utgarde Keep"))
-- pytanie czeka: nowe walki licza sie osobno, a Wyczysc zostawia je w calosci
fight(1,30) assert(A().shown) eq(ns.char.total.damage,260) eq(#ns.char.history,2) log("SWING_DAMAGE","P1","Ja",ME,"M1","Troll",MOB,5,0,1,0,0,0,nil) COMBAT.player=1 step(0.3)
A().yes.scripts.OnClick() assert(not A().shown and ns.InFight()) eq(ns.char.total.damage,65) eq(#ns.char.history,1) eq(ns.char.history[1].damage,60) log("SWING_DAMAGE","P1","Ja",ME,"M1","Troll",MOB,5,0,1,0,0,0,nil) eq(ns.char.total.damage,70) COMBAT.player=nil step(4) eq(#ns.char.history,2) eq(ns.char.fresh,nil)
step(5) assert(not A().shown,"raz odpowiedziane")
-- wymiana jednej osoby to nie nowa druzyna; Zostaw niczego nie rusza i nie pyta ponownie bez nowych danych
team("Jan","Piotr","Pawel","Nowy") step(2) assert(not A().shown) go2() go2("The Nexus","party") assert(A().shown) A().no.scripts.OnClick() eq(ns.char.total.damage,70) go2() go2("Gundrak","party") assert(not A().shown,"nic nowego od odpowiedzi") fight() go2() go2("The Oculus","party") assert(A().shown) shut()
-- ten sam loch i ci sami ludzie, ale nowa kolejka albo reset instancji
fight() go2() fire("LFG_PROPOSAL_SHOW") go2("The Oculus","party") assert(A().shown,"nowa kolejka") shut() fight() go2() fire("CHAT_MSG_SYSTEM","The Oculus has been reset.") go2("The Oculus","party") assert(A().shown,"reset instancji") shut() fight() go2() fire("CHAT_MSG_SYSTEM","Ktos has gone offline.") go2("The Oculus","party") assert(not A().shown)
-- /reload z wiszacym pytaniem: wraca
fire("LFG_PROPOSAL_SHOW") go2() ns.char.instance=nil go2("The Oculus","party") assert(A().shown) A().shown=false fire("PLAYER_ENTERING_WORLD") step(2.5) assert(A().shown and ns.char.fresh) shut()
-- druzyna w terenie, rajd, bez pytania, wylaczone
fight() go2() team("Q1","Q2") step(2) assert(A().shown and A().why.text=="Nowa druzyna") shut() fight() RAID=5 for i=1,5 do UNITS["raid"..i]=i==1 and UNITS.player or {"Z"..i,"Z"..i,"MAGE"} end fire("RAID_ROSTER_UPDATE") step(2) eq(A().why.text,"Nowy rajd") shut()
fight() ns.db.delRaidAsk=false for i=2,5 do UNITS["raid"..i]={"Y"..i,"Y"..i,"MAGE"} end fire("RAID_ROSTER_UPDATE") step(2) assert(not A().shown) eq(ns.char.total.damage,0) eq(#ns.char.history,0) ns.db.delRaidAsk=true
fight() ns.db.delRaid=false for i=2,5 do UNITS["raid"..i]={"X"..i,"X"..i,"MAGE"} end fire("RAID_ROSTER_UPDATE") step(2) assert(not A().shown) eq(ns.char.total.damage,200) ns.db.delRaid=true
ns.db.delInstance=false RAID=0 ns.char.mates=nil go2("Naxxramas","raid") assert(not A().shown) ns.db.delInstance=true ns.db.delInstanceNew=false go2() go2("Naxxramas","raid") assert(A().shown,"kazde wejscie") shut() ns.db.delInstanceNew=true go2()
-- nick jeszcze nieznany po ladowaniu: sprawdza ponownie, nie bierze go za obcego
team("Q1","Q2") step(2) shut() fight() UNITS.party1[2]=UNKNOWN fire("PARTY_MEMBERS_CHANGED") step(2) assert(not A().shown) UNITS.party1[2]="Q1" step(3) assert(not A().shown)
-- przycisk czyszczenia: pyta zawsze o wszystko
press("Wyczysc dane") assert(A().shown and A().manual) A().no.scripts.OnClick() assert(ns.HasData()) press("Wyczysc dane") A().yes.scripts.OnClick() assert(not ns.HasData()) eq(ns.char.fresh,nil)

-- == 1.4: FILTRY OSOB
team() local EN,OK,NPCB=0x548,0x518-0x10+0x8-0x8,MOB ns.Reset() UNITS.target={"B1","Lord",nil,"worldboss",level=-1} UNITS.playertarget=UNITS.target
COMBAT.player=1 local d=ns.db log("SWING_DAMAGE","P1","Ja",ME,"B1","Lord",MOB,100,0,1,0,0,0,nil)
log("SWING_DAMAGE","B1","Lord",MOB,"P1","Ja",ME,40,0,1,0,0,0,nil) log("SWING_DAMAGE","T1","Szczur",MOB,"P1","Ja",ME,7,0,1,0,0,0,nil) log("SWING_DAMAGE","W1","Wrog",0x548,"P1","Ja",ME,9,0,1,0,0,0,nil) log("SWING_DAMAGE","F1","Obcy",0x518,"B1","Lord",MOB,11,0,1,0,0,0,nil)
local c=ns.GetCurrent() eq(c.players["mob:Lord"].damage,40) eq(c.players["mob:Lord"].taken,111) step(0.3) eq(c.players["mob:Lord"].kind,"boss") eq(c.players["mob:Szczur"].kind,"unknown") eq(c.players.W1,nil) eq(c.players.F1,nil) eq(c.damage,100,"suma tylko nasza")
eq(c.players.P1.kind,"self") ns.db.mode="damage" local l=lab() eq(#l,1) d.show.boss=true l=lab() eq(l.Lord,40) ns.db.mode="targets" l=lab() eq(l.Lord,100) eq(l.Ja,40) d.show.boss=false l=lab() eq(l.Ja,nil) ns.db.mode="damage"
d.data.hostile,d.data.other,d.show.hostile=true,true,true log("SWING_DAMAGE","W1","Wrog",0x548,"P1","Ja",ME,9,0,1,0,0,0,nil) log("SWING_DAMAGE","F1","Obcy",0x518,"B1","Lord",MOB,11,0,1,0,0,0,nil) l=lab() eq(l.Wrog,9) eq(l.Obcy,11) d.data.hostile,d.data.other,d.show.hostile=false,false,false
log("UNIT_DIED",nil,nil,0x80000000,"B1","Lord",MOB) eq(c.players["mob:Lord"].deaths,1) assert(#c.players["mob:Lord"].log[1].log>=2)
UNITS.playertarget={"T1","Szczur",nil,"normal"} step(0.3) eq(c.players["mob:Szczur"],nil,"zwykle moby domyslnie nie sa zapisywane") eq(ns.char.total.players["mob:Szczur"],nil) d.data.self=false log("SWING_DAMAGE","P1","Ja",ME,"B1","Lord",MOB,100,0,1,0,0,0,nil) eq(c.players.P1.damage,100) d.data.self=true
-- nowe liczniki
log("SPELL_ENERGIZE","P1","Ja",ME,"P1","Ja",ME,1,"Potion",1,500,0) log("SPELL_AURA_BROKEN_SPELL","P1","Ja",ME,"M5","Owca",MOB,118,"Polymorph",1,133,"Fireball",4,"DEBUFF") log("SPELL_RESURRECT","P1","Ja",ME,"P2","Lowca",GR,20484,"Rebirth",8)
for i=1,4 do log("SPELL_PERIODIC_DAMAGE","P1","Ja",ME,"B1","Lord",MOB,1,"SWP",32,50,0,32,0,0,0,nil) log("SPELL_PERIODIC_HEAL","P1","Ja",ME,"P1","Ja",ME,2,"Renew",2,20,0,0,nil) step(1) end
local p=c.players.P1 eq(p.power,500) eq(p.ccbreaks,1) eq(p.res,1) eq(p.dot,3) eq(p.hot,3) eq(p.healed,80) eq(p.dt["SWP (DoT)"].n,4) eq(p.heal,80) ui()
-- wykres: czas zapisany dla mnie, okno, brak danych
eq(p.time.damage[1],150) SHIFT=1 ns.db.mode="damage" l=lab() l[1].scripts.OnClick(l[1],"LeftButton") SHIFT=false assert(ns.graphWin.shown) assert(ns.graphWin.note.text:find("Najwiecej")) for _,b in ipairs(ns.graphWin.tabs) do b.scripts.OnClick(b) end ns.OpenGraph(ns.char.total,"P1","damage") p.time=nil ns.OpenGraph(c,"P1","deaths") assert(ns.graphWin.note.text:find("Wlacz")) ns.graphWin:Hide()
-- na zywo: rajd, siec i jeden gracz; zamkniete nie wracaja
CTRL=1 l=lab() l[1].scripts.OnClick(l[1],"LeftButton") CTRL=false local w=ns.live["p:P1"] assert(w.shown and w.title.text=="Ja") for _,v in ipairs(ns.REALTIME) do ns.OpenRealtime(v.key) end step(1)
for i=1,6 do log("SWING_DAMAGE","P1","Ja",ME,"B1","Lord",MOB,100,0,1,0,0,0,nil) step(0.5) end eq(w.values[#w.values],200) eq(ns.live.dps.values[#ns.live.dps.values],200) assert(ns.live.lag.now.text=="85 ms") step(45) eq(#w.values,80) assert(ns.db.realtime.dps and not ns.db.realtime["p:P1"])
-- Alt+Z albo mapa na caly ekran: gra wola OnHide, choc okno samo nie jest schowane. Wykres gracza dalej liczy tylko jego, a okna sa zapamietane.
for _,x in pairs(ns.live) do assert(x:IsShown()) x.scripts.OnHide(x) end assert(ns.db.realtime.dps and ns.watched.P1)
do local one,all=ns.watched.P1.damage or 0,ns.flow.damage or 0 log("SWING_DAMAGE","P2","Lowca",GR,"B1","Lord",MOB,500,0,1,0,0,0,nil) eq((ns.watched.P1.damage or 0),one) assert(ns.flow.damage>all) end
ns.watched.P1=nil w.before=nil step(1) eq(w.raw[#w.raw],0) ns.watched.P1={}
for _,x in pairs(ns.live) do x:Hide() end eq(next(ns.db.realtime),nil) eq(next(ns.watched),nil)
-- Ctrl+Alt+klik usuwa postac z danych
COMBAT.player=nil step(5) CTRL,ALT=1,1 l=lab() l[1].scripts.OnClick(l[1],"LeftButton") CTRL,ALT=false,false l=lab() eq(l.Ja,nil) eq(l.Obcy,11) eq(ns.char.total.players.P1,nil)

-- == 1.4: GDZIE LICZYC, OKNO
ns.db.zones.none=false go2() assert(not ns.collecting) COMBAT.player=1 log("SWING_DAMAGE","P1","Ja",ME,"B1","Lord",MOB,100,0,1,0,0,0,nil) assert(not ns.InFight()) COMBAT.player=nil PVPZONE="combat" go2() assert(ns.collecting,"Wintergrasp") PVPZONE=false ns.db.hideIdle=true go2() assert(not ns.win.shown) SlashCmdList.BYSTANDERREC("") assert(ns.win.shown,"komenda pokazuje mimo filtra") ns.db.zones.none=true go2() assert(ns.win.shown) ns.db.hideIdle=false
ns.db.groups.solo=false go2() assert(not ns.collecting) ns.db.groups.solo=true go2() SlashCmdList.BYSTANDERREC("pauza") assert(not ns.collecting) SlashCmdList.BYSTANDERREC("pauza") assert(ns.collecting)
ns.db.autoHide=true fire("PLAYER_REGEN_DISABLED") assert(not ns.win.shown) SlashCmdList.BYSTANDERREC("") assert(ns.win.shown) SlashCmdList.BYSTANDERREC("") assert(not ns.win.shown) fire("PLAYER_REGEN_ENABLED") assert(not ns.win.shown,"schowane przez gracza") SlashCmdList.BYSTANDERREC("") ns.db.autoHide=false
-- tylko bossowie i limit walk
ns.Reset() ns.db.bossOnly=true fight() eq(#ns.char.history,0) eq(ns.char.total.damage,200) eq(ns.GetCurrent().damage,200) ns.db.bossOnly=false ns.db.maxFights=2 ns.db.time.self=true for i=1,4 do fight() end eq(#ns.char.history,2) ns.db.maxFights=15 for i=1,4 do fight() end assert(ns.char.history[3].players.P1.time) eq(ns.char.history[4].players.P1.time,nil)
-- napisy paska
ns.db.mode="damage" l=lab() eq(l[1].left.text,"1. Ja") ns.db.rank=false ns.db.perSec=false ns.db.percent=false ns.db.numbers="spaces" ns.ApplyLook() l=lab() eq(l[1].left.text,"Ja") eq(l[1].right.text,"1 800") fight(1,1234567) l=lab() eq(l[1].right.text,"2 470 934") ns.db.numbers="full" l=lab() eq(l[1].right.text,"2470934") ns.db.numbers="short" ns.db.percent=true l=lab() eq(l[1].right.text,"2.47M (100.0%)") ns.db.rank,ns.db.perSec=true,true
-- suwak: pojawia sie, gdy lista sie nie miesci
SlashCmdList.BYSTANDERREC("test") ns.win:SetHeight(100) ns.win.scripts.OnSizeChanged(ns.win) assert(ns.win.scroll.shown) ns.win.scroll:SetValue(3) eq(lab()[1].left.text:match("^%d+"),"4") ns.db.scrollbar=false ns.ApplyLook() assert(not ns.win.scroll.shown) ns.db.scrollbar=true ns.win:SetHeight(500) ns.win.scripts.OnSizeChanged(ns.win) assert(not ns.win.scroll.shown)
-- kazdy element kazdej strony opcji, dwa razy (tam i z powrotem)
local pages=0 for i=1,9 do ns.OpenConfig(i) pages=pages+1 local seen={} for _,f in ipairs(FRAMES) do if vis(f) and f.parent and f.parent.parent==ns.config and f.parent~=ns.config.header or f.rows and vis(f) then seen[#seen+1]=f end end assert(#seen>0,i)
 for _,f in ipairs(seen) do if f.scripts.OnEnter then f.scripts.OnEnter(f) f.scripts.OnLeave(f) end if f.scripts.OnClick then for _=1,2 do f.scripts.OnClick(f) step(0.05) if ColorPickerFrame.shown then ColorPickerFrame:SetColorRGB(0.1,0.2,0.3) ColorPickerFrame.cancelFunc() ColorPickerFrame:Hide() end ns.OpenConfig(i) end end
  if f.slider then for _,v in ipairs{-99,99} do f.slider:SetValue(v) end f.slider.scripts.OnMouseWheel(f.slider,-1) end if f.rows then f.scripts.OnMouseWheel(f,-1) for _,b in ipairs(f.rows) do if b.shown then b.scripts.OnClick(b) end end f.scripts.OnMouseWheel(f,9) f.rows[1].scripts.OnClick(f.rows[1]) end end end eq(pages,9) chk(BystanderRecDB)
ns.db.colors.barText={0,1,0,1} ns.db.swap=false ns.ApplyLook() ns.OpenConfig(7) local w=optbox("Belka") ColorPickerFrame:SetColorRGB(0.5,0.5,0.5) eq(ns.win.bar.vc[1],0.5) w=optbox("Mag") ColorPickerFrame:SetColorRGB(0,0,1) eq(ns.db.colors.classMAGE[3],1) eq(ns.db.colors.title[1],0.5,"otwarcie kolejnego koloru nie psuje poprzedniego") optbox("Przywroc kolory klas") eq(ns.db.colors.classMAGE,nil) ns.config:Hide() ColorPickerFrame:Hide()
-- SharedMedia
rawset(_G,"LibStub",function() return {List=function(_,k) return {"Obca "..k,"Stal"} end,Fetch=function(_,k,n) return "X\\"..n end} end) eq(ns.BarPath("Obca statusbar"),"X\\Obca statusbar") assert(ns.BarPath("Stal"):find("bar_stal")) assert(ns.BarPath("nieznana"):find("bar$")) rawset(_G,"LibStub",nil)
for a in pairs(ns.db) do ns.db[a]=nil end ns.Fill(ns.db,ns.defaults) for i=1,2 do fight() end
local kept=ns.char.history if #kept<1 then error("brak historii") end
-- ostatnie ciosy mobow, ktore nie zginely, nie moga zostawac w pamieci do konca sesji
do local rings for i=1,60 do local n,v=debug.getupvalue(ns.FinishSegment,i) if n=="rings" then rings=v end end assert(rings,"finishSegment nie sprzata ciosow")
fight() for i=1,200 do log("SWING_DAMAGE","P1","Ja",ME,"X"..i,"Szczur",MOB,10,0,1,0,0,0,nil) end assert(rings.X1 and rings.X200) NOW=NOW+30 log("SWING_DAMAGE","P1","Ja",ME,"Y1","Szczur",MOB,10,0,1,0,0,0,nil) ns.FinishSegment() assert(not rings.X1 and not rings.X200 and rings.Y1) end
ns.Reset() SlashCmdList.BYSTANDERREC("pozycja")
print(("WSZYSTKIE TESTY OK; 60k zdarzen w %.2f s; linii raportow %d"):format(el,#SENT))
