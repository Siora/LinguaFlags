local events, hooks = {}, {}
function CreateFrame() return {RegisterEvent=function() end, SetScript=function(_,k,v) events[k]=v end} end
function hooksecurefunc(obj,key,fn) local orig=obj[key]; obj[key]=function(...) local r=orig(...); fn(...); return r end end
function GetLocale() return 'deDE' end
function GetBuildInfo() return '1.60.1','71139','',16001 end
function UnitGUID() return 'Player-123-456' end
function GetPlayerInfoByGUID() return 'Warrior','WARRIOR','Undead','Scourge',2,'Secret Name','EU',60 end
function issecretvalue(v) return v=='RESTRICTED' end
function InCombatLockdown() return false end
SlashCmdList={}
C_AccountServices={GetPreferredPlaySettings=function() return 1,4 end}
C_LFGList={
 GetAvailableLanguageSearchFilter=function() return {deDE=true,enUS=true} end,
 Search=function(_,_,_,filter) hooks.filter=filter end,
 GetSearchResults=function() return 2,{1,2} end,
 GetSearchResultInfo=function(id) return {leaderName=id==1 and 'Secret Name' or 'Other Name',numMembers=1,locale='deDE',comment='Private message'} end,
 GetSearchResultLeaderInfo=function() return {name='Secret Name',level=60} end,
 GetSearchResultPlayerInfo=function() return {name='Other Name',className='Warrior'} end,
}
C_ClubFinder={ReturnMatchingGuildList=function() return {{name='Private Guild',localeSet=true,recruitmentLocale=3}} end}
assert(loadfile('LinguaFlagsDebug/Debug.lua'))('LinguaFlagsDebug')
events.OnEvent(nil,'ADDON_LOADED','LinguaFlagsDebug')
local cmd=SlashCmdList.LINGUAFLAGSDEBUG
cmd('own');cmd('target');cmd('search deDE 1');assert(hooks.filter.deDE);events.OnEvent(nil,'LFG_LIST_SEARCH_RESULTS_RECEIVED');cmd('search enUS 1');events.OnEvent(nil,'LFG_LIST_SEARCH_RESULTS_RECEIVED');cmd('guild')
local out=table.concat(LinguaFlagsDebugDB.lines,'\n')
assert(out:find('Own client: deDE',1,true));assert(out:find('locale=deDE',1,true));assert(out:find('Overlap deDE/enUS: 2',1,true));assert(out:find('recruitmentLocale=3',1,true));assert(not out:find('Secret Name',1,true));assert(not out:find('Player-123-456',1,true));assert(not out:find('Private message',1,true));assert(not out:find('Private Guild',1,true))
cmd('clear'); assert(#LinguaFlagsDebugDB.lines==0); print('PASS: smoke')
