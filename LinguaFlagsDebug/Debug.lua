local ADDON = ...
local MAX_LINES, MAX_RESULTS = 500, 100
local locales = {deDE=true,enUS=true,frFR=true,esES=true,esMX=true,itIT=true,ptBR=true,ruRU=true,koKR=true,zhCN=true,zhTW=true}
local aliases, serial, snapshots = {}, 0, {}
local lastFilter, pending = nil, nil
local frame = CreateFrame('Frame')
local report, edit
local function secret(v)
  return type(issecretvalue) == 'function' and issecretvalue(v)
end
local function plain(v)
  if secret(v) then return '<restricted>' end
  local t=type(v)
  if t=='string' or t=='number' or t=='boolean' or t=='nil' then return tostring(v) end
  return '<'..t..'>'
end
local function alias(v)
  if secret(v) or type(v)~='string' or v=='' then return nil end
  if not aliases[v] then serial=serial+1; aliases[v]='P'..serial end
  return aliases[v]
end
local function log(s)
  local db=LinguaFlagsDebugDB
  if not db then return end
  db.lines[#db.lines+1]=s
  while #db.lines>MAX_LINES do table.remove(db.lines,1) end
end
local function say(s) print('|cff72cdeaLinguaFlags Debug:|r '..s) end
local function call(label, fn, ...)
  if type(fn)~='function' then log(label..': unavailable'); return false end
  local ok,a,b,c,d,e,f,g,h=pcall(fn,...)
  if not ok then log(label..': call rejected/error'); return false end
  return true,a,b,c,d,e,f,g,h
end
local function fields(label,t)
  if secret(t) or type(t)~='table' then log(label..': '..plain(t)); return end
  local out={}
  for k,v in pairs(t) do
    if not secret(k) and type(k)=='string' then
      local lower=k:lower()
      if lower:find('locale',1,true) or lower:find('language',1,true) then
        out[#out+1]=k..'='..plain(v)
      else out[#out+1]=k end
    end
  end
  table.sort(out); log(label..': '..table.concat(out,', '))
end
local function filterText(t)
  if secret(t) or type(t)~='table' then return plain(t) end
  local a={}
  for k,v in pairs(t) do
    if not secret(k) and not secret(v) and locales[k] and v==true then a[#a+1]=k end
  end
  table.sort(a); return #a>0 and table.concat(a,',') or '(none)'
end
local function own()
  local ok,v=call('GetLocale',GetLocale); if ok then log('Own client: '..plain(v)) end
  local _,version,build,_,toc=call('GetBuildInfo',GetBuildInfo)
  log('Build: '..plain(version)..' / '..plain(build)..' / '..plain(toc))
  local api=C_AccountServices or {}
  local good,a,b,c,d=call('GetPreferredPlaySettings',api.GetPreferredPlaySettings)
  if good then log('Own play settings (only locale candidate, return #2): '..plain(b)); log('Other return types: '..type(a)..','..type(c)..','..type(d)) end
  local good2,t=call('GetPreferredLocales',api.GetPreferredLocales)
  if good2 then fields('Preferred locale structure',t) end
  local l=C_LFGList or {}
  for _,key in ipairs({'GetAvailableLanguageSearchFilter','GetDefaultLanguageSearchFilter','GetLanguageSearchFilter'}) do
    local yes,v=call(key,l[key]); if yes then log(key..': '..filterText(v)); fields(key..' fields',v) end
  end
end
local function unit(u)
  local ok,g=call('UnitGUID',UnitGUID,u)
  if not ok or secret(g) or type(g)~='string' then log(u..': no accessible GUID'); return end
  local id=alias(g)
  log('Unit '..u..' '..id)
  local good,a,b,c,d,e,f,h,i=call('GetPlayerInfoByGUID',GetPlayerInfoByGUID,g)
  if good then log('GetPlayerInfoByGUID: return types '..table.concat({type(a),type(b),type(c),type(d),type(e),type(f),type(h),type(i)},',')) end
  for _,key in ipairs({'UnitLocale','UnitLanguage','UnitClientLocale','GetPlayerLocale','GetPlayerLanguage','GetPlayerClientLocale'}) do
    -- Only test function existence: undocumented signatures are not guessed.
    log(key..': '..type(_G[key]))
  end
end
local function capture(label)
  local l=C_LFGList or {}
  local ok,total,ids=call('GetSearchResults',l.GetSearchResults)
  if not ok or secret(ids) or type(ids)~='table' then log('No accessible search result array'); return end
  log('LFG snapshot '..label..'; total='..plain(total)..'; observed filter='..(lastFilter or 'unknown'))
  local set, count={},0
  for _,id in ipairs(ids) do
    if count>=MAX_RESULTS then break end
    if not secret(id) and type(id)=='number' then
      count=count+1
      local good,t=call('GetSearchResultInfo',l.GetSearchResultInfo,id)
      if good and not secret(t) and type(t)=='table' then
        local leader=alias(t.leaderName)
        if leader then set[leader]=true end
        if count==1 then fields('Result fields',t) end
        local yes,p=call('GetSearchResultLeaderInfo',l.GetSearchResultLeaderInfo,id)
        if yes and not secret(p) and type(p)=='table' then
          leader=leader or alias(p.name); if leader then set[leader]=true end
          if count==1 then fields('Leader fields',p) end
        end
        if count==1 and not secret(t.numMembers) and type(t.numMembers)=='number' and t.numMembers>0 then
          local yes2,m=call('GetSearchResultPlayerInfo',l.GetSearchResultPlayerInfo,id,1)
          if yes2 then fields('Member fields',m) end
        end
      end
    end
  end
  local sorted={}; for k in pairs(set) do sorted[#sorted+1]=k end; table.sort(sorted)
  log('Accessible leaders ('..count..' sampled results): '..table.concat(sorted,','))
  if locales[label] then
    for k,old in pairs(snapshots) do
      if k~=label then local overlap=0; for p in pairs(set) do if old[p] then overlap=overlap+1 end end; log('Overlap '..k..'/'..label..': '..overlap) end
    end
    snapshots[label]=set
  end
end
local function guild()
  local ok,list=call('ReturnMatchingGuildList',C_ClubFinder and C_ClubFinder.ReturnMatchingGuildList)
  if not ok or secret(list) or type(list)~='table' then return end
  log('Guild recruitment entries: '..#list)
  for i,t in ipairs(list) do
    if i>20 then break end
    if not secret(t) and type(t)=='table' then log('Guild '..i..': localeSet='..plain(t.localeSet)..' recruitmentLocale='..plain(t.recruitmentLocale)); if i==1 then fields('Guild fields',t) end end
  end
end
local function show()
  if not report then
    report=CreateFrame('Frame','LinguaFlagsDebugReport',UIParent,'BackdropTemplate')
    report:SetSize(620,420); report:SetPoint('CENTER'); report:SetFrameStrata('DIALOG'); report:EnableMouse(true); report:SetMovable(true)
    report:RegisterForDrag('LeftButton'); report:SetScript('OnDragStart',function(s) s:StartMoving() end); report:SetScript('OnDragStop',function(s) s:StopMovingOrSizing() end)
    report:SetBackdrop({bgFile='Interface/Tooltips/UI-Tooltip-Background',edgeFile='Interface/Tooltips/UI-Tooltip-Border',edgeSize=16}); report:SetBackdropColor(0.04,0.05,0.08,0.98)
    local title=report:CreateFontString(nil,'OVERLAY','GameFontNormalLarge'); title:SetPoint('TOPLEFT',16,-12); title:SetText('LinguaFlags Debug - Diagnostic report')
    local close=CreateFrame('Button',nil,report,'UIPanelCloseButton'); close:SetPoint('TOPRIGHT')
    local scroll=CreateFrame('ScrollFrame',nil,report,'UIPanelScrollFrameTemplate'); scroll:SetPoint('TOPLEFT',16,-42); scroll:SetPoint('BOTTOMRIGHT',-34,48)
    edit=CreateFrame('EditBox',nil,scroll); edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetFontObject(ChatFontNormal); edit:SetWidth(555); edit:SetScript('OnEscapePressed',function(s) s:ClearFocus() end); scroll:SetScrollChild(edit)
    local btn=CreateFrame('Button',nil,report,'UIPanelButtonTemplate'); btn:SetSize(180,25); btn:SetPoint('BOTTOMLEFT',16,12); btn:SetText('Select all (Ctrl+C)'); btn:SetScript('OnClick',function() edit:SetFocus(); edit:HighlightText() end)
  end
  edit:SetText(table.concat(LinguaFlagsDebugDB.lines,'\n')); edit:SetCursorPosition(0); report:Show()
end
local function scan(locale,category)
  if not locales[locale] or not category or category<1 or category~=math.floor(category) then say('Usage: /lfd search deDE <categoryID>'); return end
  if pending then say('A search is pending; wait or /lfd cancel'); return end
  if InCombatLockdown and InCombatLockdown() then say('Not in combat.'); return end
  local l=C_LFGList or {}; if type(l.Search)~='function' then say('Search unavailable'); return end
  pending={locale=locale}; lastFilter='requested '..locale
  local ok=call('Manual C_LFGList.Search',l.Search,category,0,0,{[locale]=true})
  if not ok then pending=nil; say('Search rejected. Use the normal group finder and /lfd lfg.'); return end
  local token=pending
  if C_Timer and C_Timer.After then C_Timer.After(15,function() if pending==token then pending=nil; log('Search timeout'); say('Search timed out.') end end) end
  say('Search requested; wait for results.')
end
SLASH_LINGUAFLAGSDEBUG1='/lfd'
SlashCmdList.LINGUAFLAGSDEBUG=function(msg)
  local cmd,args=msg:match('^(%S*)%s*(.-)%s*$'); cmd=cmd:lower()
  if cmd=='own' then own(); say('Own API captured.')
  elseif cmd=='target' then unit('target'); say('Target captured.')
  elseif cmd=='lfg' then capture(args~='' and args or 'manual'); say('Current results captured.')
  elseif cmd=='guild' then guild(); say('Guild results captured.')
  elseif cmd=='search' then local loc,cat=args:match('^(%S+)%s+(%d+)$'); scan(loc,tonumber(cat))
  elseif cmd=='categories' then local ok,t=call('GetAvailableCategories',C_LFGList and C_LFGList.GetAvailableCategories); if ok and type(t)=='table' and not secret(t) then for _,id in ipairs(t) do if not secret(id) and type(id)=='number' then local yes,info=call('GetLfgCategoryInfo',C_LFGList.GetLfgCategoryInfo,id); log('Category '..id..': '..(yes and not secret(info) and type(info)=='table' and plain(info.name) or '?')) end end end; show()
  elseif cmd=='cancel' then pending=nil; say('Pending capture cancelled.')
  elseif cmd=='clear' then LinguaFlagsDebugDB.lines={}; aliases={}; serial=0; snapshots={}; say('Local report cleared.')
  elseif cmd=='report' or cmd=='' then show()
  else say('/lfd own | target | lfg [locale] | guild | categories | search <locale> <categoryID> | report | clear | cancel') end
end
frame:RegisterEvent('ADDON_LOADED'); frame:RegisterEvent('LFG_LIST_SEARCH_RESULTS_RECEIVED'); frame:RegisterEvent('LFG_LIST_SEARCH_FAILED')
frame:SetScript('OnEvent',function(_,event,arg)
  if event=='ADDON_LOADED' and arg==ADDON then
    LinguaFlagsDebugDB=type(LinguaFlagsDebugDB)=='table' and LinguaFlagsDebugDB or {}; LinguaFlagsDebugDB.lines=type(LinguaFlagsDebugDB.lines)=='table' and LinguaFlagsDebugDB.lines or {}; log('--- New session (player aliases reset) ---')
    if C_LFGList and type(C_LFGList.Search)=='function' and hooksecurefunc then
      pcall(hooksecurefunc,C_LFGList,'Search',function(_,_,_,filter) lastFilter=filterText(filter) end)
    end
    say('0.1.0 loaded. /lfd help')
  elseif event=='LFG_LIST_SEARCH_RESULTS_RECEIVED' and pending then local loc=pending.locale; pending=nil; capture(loc); say('Search captured: '..loc)
  elseif event=='LFG_LIST_SEARCH_FAILED' and pending then pending=nil; log('Search failed'); say('Search failed.') end
end)
