NOW=1000; CHAT={}; SENT={}; CLEARS=0; FRAMES={}; COMBAT={}; RAID=0; PARTY=0; UNITS={}; TARGETBOSS=nil; BUFFS={}
bit={band=function(a,b) local r,p=0,1 while a>0 and b>0 do if a%2==1 and b%2==1 then r=r+p end a=math.floor(a/2) b=math.floor(b/2) p=p*2 end return r end}
floor=math.floor; date=os.date
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
function GetTime() return NOW end
local M={}
local function def(names) for n in names:gmatch("%S+") do M[n]=M[n] or function() end end end
-- metody istniejace w kliencie 3.3.5a, bez efektu w atrapie
def[[RegisterForClicks RegisterForDrag SetMovable SetResizable SetMinResize SetMaxResize EnableMouse EnableMouseWheel
 SetClampedToScreen StartMoving StartSizing StopMovingOrSizing SetFrameLevel SetShadowColor SetShadowOffset SetHighlightTexture SetNormalTexture SetUserPlaced]]
local function new(kind,parent,layer) local o=setmetatable({kind=kind,parent=parent,layer=layer,pts={},scripts={},shown=true,ev={},kids={},w=0,h=0},{__index=M}) if parent then table.insert(parent.kids,o) end return o end
function CreateFrame(k,name,parent) local f=new(k,parent) FRAMES[#FRAMES+1]=f if name then _G[name]=f end return f end
function M:CreateTexture(_,l) return new("Texture",self,l) end
function M:CreateFontString(_,l) return new("Font",self,l) end
function M:GetHighlightTexture() self.hlt=self.hlt or new("Texture") return self.hlt end
function M:SetScript(n,f) self.scripts[n]=f end
function M:RegisterEvent(e) self.ev[e]=true end
function M:UnregisterEvent(e) self.ev[e]=nil end
function M:Show() self.shown=true end
function M:Hide() local w=self.shown self.shown=false if w and self.scripts.OnHide then self.scripts.OnHide(self) end end
function M:IsShown() return self.shown end
function M:SetPoint(p,a,b,c,d)
 local rel,rp,x,y=self.parent,p,0,0
 if type(a)=="number" then x,y=a,b elseif a~=nil then rel=a if type(b)=="string" then rp,x,y=b,c or 0,d or 0 else x,y=b or 0,c or 0 end end
 for i,q in ipairs(self.pts) do if q[1]==p then table.remove(self.pts,i) break end end
 table.insert(self.pts,{p,rel,rp,x,y}) end
function M:SetAllPoints(r) r=r or self.parent self.pts={{"TOPLEFT",r,"TOPLEFT",0,0},{"BOTTOMRIGHT",r,"BOTTOMRIGHT",0,0}} end
function M:ClearAllPoints() self.pts={} end
function M:GetPoint() local p=self.pts[1] return p[1],p[2],p[3],p[4],p[5] end
function M:SetWidth(v) assert(type(v)=="number") self.w=v end
function M:SetHeight(v) assert(type(v)=="number") self.h=v end
function M:GetWidth() return self.w end
function M:GetHeight() return self.h end
function M:GetLeft() return 700 end
function M:GetCenter() return 0,0 end
function M:GetEffectiveScale() return 1 end
function M:SetScale(s) self.scale=s end
function M:SetFrameStrata(s) self.strata=s end
function M:SetBackdrop(b) self.bd=b end
function M:SetBackdropColor(...) self.bdc={...} end
function M:SetBackdropBorderColor(...) self.bdb={...} end
function M:SetTexture(a,b,c,d) if type(a)=="number" then self.rgba={a,b,c,d or 1} self.tex=nil else self.tex=a self.rgba=nil end end
function M:SetTexCoord(...) self.tc={...} end
function M:SetVertexColor(...) self.vc={...} end
function M:SetGradientAlpha(...) self.grad={...} end
function M:SetFont(f,s) assert(s) self.font=s end
function M:SetText(t) if self.kind=="Font" then assert(self.font,"Font not set") end self.text=t and tostring(t) end
function M:SetTextColor(...) self.tcol={...} end
function M:SetJustifyH(j) self.j=j end
function M:GetStringWidth() return #(self.text or ""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")*(self.font or 12)*0.42 end
function M:SetStatusBarTexture(t) self.sbt=t end
function M:SetStatusBarColor(...) self.sbc={...} end
function M:SetMinMaxValues() end
function M:SetValue(v) assert(v==v) self.val=v end
UIParent=new("Frame"); UIParent.w=1100; UIParent.h=560; Minimap=CreateFrame("Frame",nil,UIParent); Minimap.w=140; Minimap.h=140; Minimap:SetPoint("TOPRIGHT",-20,-20)
TIP={} TIPTEXT=""
GameTooltip=setmetatable({},{__index=function(_,k) assert(({SetOwner=1,ClearAllPoints=1,SetPoint=1,AddLine=1,AddDoubleLine=1,Show=1,Hide=1,SetText=1})[k],k) return function(_,a,b) if k=="AddLine" or k=="AddDoubleLine" then assert(a~=nil) TIP[#TIP+1]={a,k=="AddDoubleLine" and b or nil} elseif k=="SetText" then TIPTEXT=a elseif k=="SetOwner" then TIP={} end end end})
DEFAULT_CHAT_FRAME={AddMessage=function(_,m) CHAT[#CHAT+1]=m end}
SlashCmdList={}; StaticPopupDialogs={}; UISpecialFrames={}; POPUP=false
function StaticPopup_Show(n) assert(StaticPopupDialogs[n]) POPUP=n end
function SendChatMessage(m,c,l,t) assert(#m<255 and not m:find("|")) SENT[#SENT+1]=c..":"..m end
function CombatLogClearEntries() CLEARS=CLEARS+1 end
function GetNumRaidMembers() return RAID end
function GetNumPartyMembers() return PARTY end
function IsInGuild() return 1 end
INST={"Northrend","none"}
function GetInstanceInfo() return INST[1],INST[2] end
function UnitGUID(u) return UNITS[u] and UNITS[u][1] end
function UnitName(u) if UNITS[u] then return UNITS[u][2] end end
function UnitClass(u) if UNITS[u] then return UNITS[u][3],UNITS[u][3] end end
function UnitExists(u) return UNITS[u] and 1 end
function UnitAffectingCombat(u) return COMBAT[u] end
function UnitClassification(u) return UNITS[u] and UNITS[u][4] or "normal" end
function UnitIsPlayer() end function UnitIsFriend() end function UnitIsFeignDeath() end
function UnitBuff(u,n) local c=BUFFS[u..n] if c then return n,"","",0,nil,30,NOW+20,c end end
function GetPlayerInfoByGUID() return "Mag","MAGE" end
local SP={[48066]="Power Word: Shield",[47753]="Divine Aegis",[58597]="Sacred Shield",[43010]="Fire Ward",[43039]="Ice Barrier"}
function GetSpellInfo(id) if id==0 then return end return SP[id] or ("Spell"..id),"","Interface\\Icons\\x" end
function GetCursorPosition() return 5,5 end
RAID_CLASS_COLORS={} for k,v in pairs{ROGUE={1,.96,.41},MAGE={.41,.8,.94},DEATHKNIGHT={.77,.12,.23},HUNTER={.67,.83,.45},WARLOCK={.58,.51,.79},WARRIOR={.78,.61,.43},SHAMAN={0,.44,.87},PALADIN={.96,.55,.73},PRIEST={1,1,1},DRUID={1,.49,.04}} do RAID_CLASS_COLORS[k]={r=v[1],g=v[2],b=v[3]} end
CLASS_ICON_TCOORDS={} for k in pairs(RAID_CLASS_COLORS) do CLASS_ICON_TCOORDS[k]={0,.25,0,.25} end
function fire(e,...) for _,f in ipairs(FRAMES) do if f.ev[e] then f.scripts.OnEvent(f,e,...) end end end
function vis(f) while f do if not f.shown then return false end f=f.parent end return true end
function step(t) local n=math.floor(t/0.05+0.5) for i=1,n do NOW=NOW+0.05 for _,f in ipairs(FRAMES) do if f.scripts.OnUpdate and vis(f) then f.scripts.OnUpdate(f,0.05) end end end end
function log(...) fire("COMBAT_LOG_EVENT_UNFILTERED",NOW,...) end

UNKNOWN="Nieznany" INSTTYPE="none" function IsInInstance() return INSTTYPE~="none",INSTTYPE end
getmetatable(UIParent).__index.GetFrameLevel=function() return 2 end

PETSUM=0

ERR_CHAT_PLAYER_NOT_FOUND_S="No player named '%s' is currently playing."
CHANNELS={} function GetChannelList() return unpack(CHANNELS) end
do local M=getmetatable(UIParent).__index
for n in ("SetOrientation SetValueStep SetAutoFocus SetTextInsets SetMaxLetters HighlightText"):gmatch("%S+") do M[n]=function() end end
function M:SetThumbTexture(t) self.thumb=self:CreateTexture(nil,"OVERLAY") self.thumb:SetTexture(t) self.thumb:SetPoint("LEFT",90,0) end
function M:GetThumbTexture() return self.thumb end
function M:SetFocus() FOCUS=self if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end end
function M:ClearFocus() if FOCUS==self then FOCUS=false if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end end end
local cf=CreateFrame function CreateFrame(k,...) local f=cf(k,...) if k=="Slider" then f.SetValue=function(s,v) s.val=v if s.scripts.OnValueChanged then s.scripts.OnValueChanged(s,v) end end f.GetValue=function(s) return s.val end end if k=="EditBox" then f.kind="EditBox" f.GetText=function(s) return s.text or "" end end return f end
end FOCUS=false

-- nowe w 1.4: suwaki, kolory, wykresy, miejsca
do local M=getmetatable(UIParent).__index
function M:SetAlpha(a) self.alpha=a end
function M:SetMinMaxValues(a,b) assert(a<=b) self.low,self.top=a,b end
local cf=CreateFrame function CreateFrame(k,...) local f=cf(k,...) if k=="Slider" then local set=f.SetValue f.SetValue=function(s,v) if s.low then v=math.max(s.low,math.min(s.top,v)) end set(s,v) end end return f end
end
SHIFT,CTRL,ALT=false,false,false function IsShiftKeyDown() return SHIFT end function IsControlKeyDown() return CTRL end function IsAltKeyDown() return ALT end
GHOST=false function UnitIsGhost() return GHOST end PVPZONE=false function GetZonePVPInfo() return PVPZONE end
function UnitPlayerControlled(u) return UNITS[u] and UNITS[u].pc end function UnitLevel(u) return UNITS[u] and UNITS[u].level or 80 end
function GetFramerate() return 60 end function GetNetStats() return 1.5,0.3,85 end
INSTANCE_RESET_SUCCESS="%s has been reset."
ColorPickerFrame=CreateFrame("Frame",nil,UIParent) ColorPickerFrame.shown=false
function ColorPickerFrame:SetColorRGB(r,g,b) self.rgb={r,g,b} if self.func then self.func() end end
function ColorPickerFrame:GetColorRGB() return unpack(self.rgb) end
OpacitySliderFrame=CreateFrame("Slider",nil,UIParent) OpacitySliderFrame.shown=false OpacitySliderFrame.val=0
