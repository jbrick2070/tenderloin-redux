import assert from 'node:assert/strict';
import { useMenuRow } from './godot-menu-browser.mjs';
import {mkdir,writeFile} from 'node:fs/promises';

// PRIVATE fault profiles derived from an earned full-run save. These do not
// replace genuine progression or the original import/audio/accessibility matrix.
export async function verifyPersistence(browser,{base,full,output,errors,external,sizes=[{width:1100,height:760},{width:390,height:667},{width:320,height:667}]}){
 const SAVE='tenderloin-redux.godot.save.v1',SETTINGS='tenderloin-redux.godot.settings.v1',LEGACY='tenderloin-redux.save.v1';
 const results=[];await mkdir(output,{recursive:true});
 for(const size of sizes){
  const touch=size.width<600,ctx=await browser.newContext({viewport:size,hasTouch:touch});
  await ctx.tracing.start({screenshots:true,snapshots:true,sources:true});
  await ctx.addInitScript(()=>{window.__tenderloinPressSettleMs=0;});
  await ctx.addInitScript(()=>{const originalEval=window.eval;window.__persistenceNullBridge=false;window.eval=function(code){if(window.__persistenceNullBridge&&String(code).includes('window.localStorage.setItem('))return null;return (0,originalEval)(code);};const set=Storage.prototype.setItem;window.__persistenceReject=[];window.__persistenceFaults=[];Storage.prototype.setItem=function(k,v){if(this===localStorage&&window.__persistenceReject.includes(k)){window.__persistenceFaults.push({key:k,bytes:new TextEncoder().encode(v).length});throw new DOMException('Isolated persistence refusal','QuotaExceededError');}return set.call(this,k,v);};});
  const page=await ctx.newPage();let stage='startup',failed=null;
  ctx.on('request',r=>{if(![base,'data:','blob:'].some(p=>r.url().startsWith(p)))external.push(r.url());});
  page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(m.type()==='error')errors.push(m.text());});
  const snap=()=>page.evaluate(()=>window.__tenderloinGodotA11ySnapshot);
  const storage=()=>page.evaluate(keys=>Object.fromEntries(keys.map(k=>[k,localStorage.getItem(k)])),[SAVE,SETTINGS,LEGACY]);
  const settle=async()=>{const f=(await snap()).ui_frame;await page.waitForFunction(f=>{const s=window.__tenderloinGodotA11ySnapshot;return s.ui_frame>f+4&&!s.layout_refit_pending&&!s.programme_studio?.layout_pending&&!s.shared_panel?.layout_pending&&!s.rhythm_circle?.layout_pending&&!s.mural_workshop?.layout_pending;},f);};
  async function ready(){await page.locator('#status').waitFor({state:'hidden',timeout:60000});await page.waitForFunction(()=>window.__tenderloinGodotA11ySnapshot?.startup_pending&&!window.__tenderloinGodotA11ySnapshot.layout_refit_pending);await page.keyboard.press('Escape');await settle();}
  async function seed(value=null){await page.evaluate(({SAVE,SETTINGS,LEGACY,value})=>{window.__persistenceReject=[];if(value===null)localStorage.removeItem(SAVE);else localStorage.setItem(SAVE,value);localStorage.setItem(SETTINGS,JSON.stringify({schema:SETTINGS,version:1,neighborhood_voices:false,reward_sounds:true}));if(localStorage.getItem(LEGACY)===null)localStorage.setItem(LEGACY,'private-persistence-sentinel');},{SAVE,SETTINGS,LEGACY,value});await page.reload();await ready();}
  async function reject(keys){await page.evaluate(keys=>window.__persistenceReject=keys,keys);}
  async function tap(b){assert.ok(b?.visible&&!b.disabled&&b.width>=44&&b.height>=44,`actual enabled44px action at ${stage}`);assert.ok(b.x>=-1&&b.y>=-1&&b.x+b.width<=size.width+1&&b.y+b.height<=size.height+1,`action visible in viewport at ${stage}`);const s=await snap(),c=await page.locator('#canvas').boundingBox(),x=c.x+(b.x+b.width/2)*c.width/s.viewport_width,y=c.y+(b.y+b.height/2)*c.height/s.viewport_height;if(touch)await page.touchscreen.tap(x,y);else await page.mouse.click(x,y);await settle();}
  async function sounds(){await useMenuRow(page,'sounds_control',tap);}
  async function queue(input,expected='imported'){const seq=(await snap()).seq;await page.evaluate(raw=>window.__tenderloinQueueBrowserSaveJson(raw),JSON.stringify(input));await page.waitForFunction(({seq,expected})=>{const s=window.__tenderloinGodotA11ySnapshot;return s.seq>seq&&s.browser_import_status===expected;},{seq,expected});await settle();}
  async function capture(name){await page.screenshot({path:`${output}/${size.width}-${name}.png`});await writeFile(`${output}/${size.width}-${name}.json`,JSON.stringify({snapshot:await snap(),storage:await storage(),faults:await page.evaluate(()=>window.__persistenceFaults)},null,2));}
  function warning(s,preferences=false){assert.match(s.progress_text,preferences?/Preferences are visit-only/:/Visit-only:/);assert.match(s.announcement,preferences?/Preferences are visit-only/:/Visit-only:/);assert.ok(!s.music_playing);const r=s.header_control;assert.ok(r.y>=0&&r.y+r.height<=size.height,'warning header remains in viewport');}
  const checks={...size,touch,privateFixture:true};
  try{
   await page.goto(base);await ready();
   stage='stale-tab';
   await seed(full);
   const other = await ctx.newPage();
   try {
     await other.goto(new URL('index.icon.png', base).href);
     await other.evaluate(key => localStorage.removeItem(key), SAVE);
     await queue({version:1,core:{greeted:true}});
     assert.equal((await storage())[SAVE], null, 'a stale import cannot resurrect progress cleared in a second tab');
     assert.match((await snap()).progress_text, /Please reload/);
     checks.clearedInOtherTab = true;
   } finally { await other.close(); }

   stage='read-denied';
   await seed();
   await page.evaluate(({key, raw}) => {
     localStorage.setItem(key, raw);
     const read = Storage.prototype.getItem;
     Storage.prototype.getItem = function (k) {
       if (k === key) {
         Storage.prototype.getItem = read;
         throw new DOMException('Read refused', 'SecurityError');
       }
       return read.call(this, k);
     };
   }, {key:SAVE, raw:full});
   await queue({version:1,core:{greeted:true}});
   assert.equal((await storage())[SAVE], full, 'a denied read cannot authorize a write');
   assert.match((await snap()).progress_text, /Visit-only/);
   checks.readDenied = true;
   stage='occupied-backup';
   const unreadable = '{"version":';
   await page.evaluate(key => localStorage.setItem(key + '.unread', ''), SAVE);
   await seed(unreadable);
   await queue({version:1,core:{greeted:true}});
   const backups = await page.evaluate(key => [localStorage.getItem(key + '.unread'), localStorage.getItem(key + '.unread2')], SAVE);
   assert.deepEqual(backups, ['', unreadable], 'even an empty backup belongs to the earlier save');
   assert.equal(JSON.parse((await storage())[SAVE]).version, 1);
   checks.occupiedBackup = true;
   stage='settings';await seed();const nullBaseline=await storage();await page.evaluate(()=>window.__persistenceNullBridge=true);await sounds();warning(await snap(),true);assert.deepEqual(await storage(),nullBaseline);await capture('null-bridge-refused');await page.evaluate(()=>window.__persistenceNullBridge=false);await seed();const initial=await storage();await reject([SETTINGS]);await sounds();let s=await snap();assert.equal(s.reward_sounds_enabled,false);warning(s,true);assert.deepEqual(await storage(),initial);await capture('settings-refused');await page.reload();await ready();assert.equal((await snap()).reward_sounds_enabled,true);await reject([SETTINGS]);await sounds();warning(await snap(),true);
   await reject([]);await sounds();await sounds();s=await snap();assert.equal(s.reward_sounds_enabled,false);assert.ok(!s.progress_text.includes('visit-only'));assert.equal((await storage())[SAVE],initial[SAVE]);await page.reload();await ready();assert.equal((await snap()).reward_sounds_enabled,false);checks.settingsRecovery=true;
   stage='progress';await seed();await queue({version:1,core:{greeted:true}});const baseline=await storage();await reject([SAVE]);await queue({version:1,core:{greeted:true,history:true}});s=await snap();warning(s);assert.equal(s.history_read,true);assert.deepEqual(await storage(),baseline);assert.match(s.info_reader.text,/Visit-only/);assert.ok(!s.info_reader.text.includes('Saved to'));await capture('progress-refused');
   await reject([]);await queue({version:1,core:{greeted:true,blackhawk:true}});const recovered=await storage();assert.equal(JSON.parse(recovered[SAVE]).save_seq,JSON.parse(baseline[SAVE]).save_seq+1);assert.ok(!(await snap()).progress_text.includes('Visit-only'));await page.reload();await ready();assert.equal((await snap()).history_read,true);assert.equal((await snap()).blackhawk_discovered,true);assert.deepEqual(await storage(),recovered);checks.progressRecovery=true;
   stage='empty-store';await seed();await reject([SAVE]);await queue({version:1,core:{greeted:true,history:true}});warning(await snap());assert.equal((await storage())[SAVE],null);await page.reload();await ready();assert.equal((await snap()).history_read,false);checks.absentStore=true;
   stage='optional';await seed(full);await page.keyboard.press('F6');await settle();await tap((await snap()).programme_studio.buttons[8]);await tap((await snap()).programme_studio.buttons[7]);let g=(await snap()).programme_studio.gathering;assert.ok(g.visible);await tap(g.buttons[0]);g=(await snap()).programme_studio.gathering;await tap(g.buttons[5]);const populated=(await snap()).programme_studio.gathering,stored=await storage();
   await queue({version:1,core:{greeted:true},optional:{huge:'x'.repeat(8300)}},'error');assert.deepEqual((await snap()).programme_studio.gathering,populated);assert.deepEqual(await storage(),stored);assert.match((await snap()).announcement,/Nothing changed/);
   await queue({version:1,core:{greeted:true},optional:{first:'x'.repeat(5000)}});s=await snap();warning(s);assert.equal(s.programme_studio.gathering.order.length,0);assert.deepEqual(await storage(),stored);await capture('optional-visit-only');
   await queue({version:1,core:{greeted:true},optional:{second:'y'.repeat(4000)}},'error');assert.deepEqual(await storage(),stored);assert.match((await snap()).announcement,/Nothing changed/);await page.reload();await ready();assert.deepEqual(await storage(),stored);checks.optionalRefusalAndVisitReset=true;
   stage='studio';await seed(full);await reject([SAVE]);await page.keyboard.press('F6');await settle();let h=(await snap()).programme_studio;const originalDraft=h.draft;await tap(h.buttons[0]);h=(await snap()).programme_studio;const move=h.buttons[5].disabled?6:5;const stable=await storage();await tap(h.buttons[move]);h=(await snap()).programme_studio;assert.notDeepEqual(h.draft,originalDraft);assert.match(h.text,/Visit-only/);assert.match((await snap()).announcement,/Visit-only/);assert.deepEqual(await storage(),stable);await capture('studio-refused');await page.keyboard.press('Escape');await settle();await page.keyboard.press('F6');await settle();assert.match((await snap()).programme_studio.text,/Visit-only/);await reject([]);await tap((await snap()).programme_studio.buttons[move===5?6:5]);assert.ok(!(await snap()).programme_studio.text.includes('Visit-only'));const studioRecovered=await storage();assert.notEqual(studioRecovered[SAVE],stable[SAVE]);const recoveredDraft=(await snap()).programme_studio.draft;assert.deepEqual(JSON.parse(studioRecovered[SAVE]).programme.order,recoveredDraft);assert.equal(studioRecovered[SETTINGS],stable[SETTINGS]);await page.reload();await ready();await page.keyboard.press('F6');await settle();assert.deepEqual((await snap()).programme_studio.draft,recoveredDraft);assert.deepEqual(await storage(),studioRecovered);checks.studio=true;
   const source=JSON.parse(full),order=['stories','beats','pause','art'];assert.equal(source.hosting.results.length,4);assert.deepEqual(new Set(source.hosting.results.map(x=>x.id)),new Set(order));
   function partial(activity){const f=structuredClone(source);f.programme.order=order;f.programme.published=order;f.hosting.order=order;f.hosting.results=order.slice(0,order.indexOf(activity)).map(id=>source.hosting.results.find(r=>r.id===id));f.civic={...f.civic,phase:'idle',result:null};f.film={...f.film,phase:'idle',result:null,captured:[]};return JSON.stringify(f);}
   stage='shared-panel';await seed(partial('art'));await reject([SAVE]);await page.keyboard.press('F7');await settle();let a=(await snap()).shared_panel;const oldTiles=a.value.tiles;const artStorage=await storage();await tap(a.buttons[0]);a=(await snap()).shared_panel;assert.notDeepEqual(a.value.tiles,oldTiles);assert.match(a.text,/Visit-only/);assert.match((await snap()).announcement,/Visit-only/);assert.deepEqual(await storage(),artStorage);await capture('panel-refused');await page.keyboard.press('Escape');await settle();await page.keyboard.press('F7');await settle();assert.equal(((await snap()).shared_panel.text.match(/Visit-only/g)||[]).length,1);await reject([]);await tap((await snap()).shared_panel.buttons[1]);assert.ok(!(await snap()).shared_panel.text.includes('Visit-only'));await page.keyboard.press('Escape');await settle();const artRecovered=await storage();await page.reload();await ready();await page.keyboard.press('F7');await settle();assert.deepEqual((await snap()).shared_panel.value.tiles,JSON.parse(artRecovered[SAVE]).hosting.draft.tiles);checks.sharedPanel=true;
   stage='rhythm';await seed(partial('beats'));await reject([SAVE]);await page.keyboard.press('F3');await settle();let r=(await snap()).rhythm_circle;const oldPattern=r.pattern,rhythmStorage=await storage();await tap(r.pads[0]);r=(await snap()).rhythm_circle;assert.notEqual(r.pattern,oldPattern);assert.match(r.message,/Visit-only/);await tap(r.options[0]);assert.equal((await snap()).rhythm_circle.pattern,0);assert.deepEqual(await storage(),rhythmStorage);await tap((await snap()).rhythm_circle.options[3]);await page.keyboard.press('F3');await settle();r=(await snap()).rhythm_circle;assert.ok(r.practice);assert.match(r.message,/Practice copy only.*hosted result is unchanged/);assert.match((await snap()).announcement,/Visit-only/);await capture('rhythm-practice-refused');await tap(r.pads[0]);await tap((await snap()).rhythm_circle.options[3]);assert.equal((await snap()).rhythm_circle.pattern,0);assert.deepEqual(await storage(),rhythmStorage);checks.rhythm=true;
   stage='mural';await seed(full);await page.keyboard.press('KeyM');await page.waitForFunction(()=>{const s=window.__tenderloinGodotA11ySnapshot;return s.mural_detail?.panel.visible&&!s.player_grounding.path_active;},{},{timeout:90000});await settle();await page.keyboard.press('F2');await settle();assert.ok((await snap()).mural_workshop.visible);await tap((await snap()).mural_workshop.stories_entry);await reject([SAVE]);let m=(await snap()).mural_workshop.stories;const muralStorage=await storage();await tap(m.buttons[0]);await tap((await snap()).mural_workshop.stories.buttons[3]);m=(await snap()).mural_workshop.stories;assert.match(m.reader.text,/Visit-only/);assert.deepEqual(await storage(),muralStorage);await tap(m.buttons[10]);assert.match((await snap()).mural_workshop.stories.reader.text,/Visit-only/);await capture('mural-refused');await page.keyboard.press('Escape');await settle();await tap((await snap()).mural_workshop.stories_entry);assert.match((await snap()).mural_workshop.stories.reader.text,/Visit-only/);await reject([]);await tap((await snap()).mural_workshop.stories.buttons[1]);await tap((await snap()).mural_workshop.stories.buttons[4]);assert.ok(!(await snap()).mural_workshop.stories.reader.text.includes('Visit-only'));const muralRecovered=await storage(),recoveredScenes=(await snap()).mural_workshop.stories.scenes;assert.notEqual(muralRecovered[SAVE],muralStorage[SAVE]);assert.deepEqual(JSON.parse(muralRecovered[SAVE]).mural_scenes,recoveredScenes);assert.equal(muralRecovered[SETTINGS],muralStorage[SETTINGS]);await page.reload();await ready();await page.keyboard.press('KeyM');await page.waitForFunction(()=>{const s=window.__tenderloinGodotA11ySnapshot;return s.mural_detail?.panel.visible&&!s.player_grounding.path_active;},{},{timeout:90000});await settle();await page.keyboard.press('F2');await settle();await tap((await snap()).mural_workshop.stories_entry);assert.deepEqual((await snap()).mural_workshop.stories.scenes,recoveredScenes);assert.deepEqual(await storage(),muralRecovered);checks.mural=true;
   assert.equal((await storage())[LEGACY],'private-persistence-sentinel');checks.legacyUnchanged=true;results.push(checks);
  }catch(error){failed={stage,message:error.message,stack:error.stack};await capture('failure').catch(()=>{});throw error;}
  finally{await ctx.storageState({path:`${output}/${size.width}-available-profile.json`});await ctx.tracing.stop({path:`${output}/${size.width}-trace.zip`});await writeFile(`${output}/${size.width}-receipt.json`,JSON.stringify({checks,failed,stage,limits:'Isolated synthetic faults, actual canvas mouse/touch and production import queue. No actual file-picker, physical phone, speech output or post-open native disk-failure proof.'},null,2));await ctx.close();}
 }
 return results;
}
