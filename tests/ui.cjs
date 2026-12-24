const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const pw = require('playwright-core');
const {url,pin}=JSON.parse(fs.readFileSync(process.env.TEST_SESSION,'utf8'));
const [base,token]=url.split('#');
const http = async (op,headers={},values={}) => fetch(base+'control',{
  method:'POST',headers:{'Content-Type':'application/json','X-Mando':token,...headers},
  body:JSON.stringify({op,...values})});
async function verify(){
  assert.equal((await http('state',{'X-Mando':'wrong'})).status,401);
  assert.equal((await http('state',{Origin:'https://example.com'})).status,403);
  for(const value of [-1,101,false,0.4,'4']) assert.equal((await http('level',{},{value})).status,400);
  assert.equal((await http('state')).status,200);
  assert.ok((await (await http('other')).json()).error);
  for(let i=0;i<8;i++)assert.equal((await http('pair',{},{pin:'000000'})).status,401);
  assert.equal((await http('pair',{},{pin:'000000'})).status,429);
  console.log('Authentication, rate limits and value checks OK');
}
async function mobile(engine,exe){
  const browser=await pw[engine].launch({executablePath:exe||undefined,headless:true});
  try{
    const page=await browser.newPage({isMobile:true,hasTouch:true,viewport:{width:390,height:780}});
    page.setDefaultTimeout(5500);
    const errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    await page.goto(base);
    await page.fill('#pin',pin); await page.tap('#connect');
    await page.waitForSelector('#status.ok');
    const p=await browser.newPage({isMobile:true,hasTouch:true,viewport:{width:390,height:780}});
    p.setDefaultTimeout(5500);
    p.on('pageerror',e=>errors.push(e.message));
    await p.goto(url);
    await p.waitForSelector('#status.ok');
    assert.equal(p.url(),base);
    // Simulate every command that could change playback or volume on the actual Mac.
    const mock={active:true,source:'Disney+',playing:false,title:'Viaje al océano',elapsed:126,duration:3500,output:'HDMI',
          keys:true,canVolume:true,canSeek:true,canPlay:true,step:10,volumeStep:10,playerVolume:50,muted:false};
    const ops=[];
    await p.route('**/control',r=>{
      const {op,value}=r.request().postDataJSON();
      if(op!=='state') ops.push(op);
      if(op==='toggle') mock.playing=!mock.playing;
      if(op==='level') mock.playerVolume=value;
      if(op==='mute') mock.muted=!mock.muted;
      return r.fulfill({json:mock});
    });
    await p.evaluate(()=>refresh());
    await p.waitForSelector('text=Viaje al océano');
    for(const op of ['toggle','back','next','mute','mute']){
      const count=ops.length;
      await p.tap('[data-op="'+op+'"]');
      await p.waitForFunction(n=>!busy && seq>n,0);
      assert.equal(ops[count],op);
    }
    const box=await p.locator('#level').boundingBox();
    for(const x of [.85,.20]){
      await p.touchscreen.tap(box.x+box.width*x,box.y+box.height/2);
      await p.waitForFunction(x=>!busy && nextLevel===null && (x>.5?state.playerVolume>60:state.playerVolume<40),x);
    }
    await p.screenshot({path:path.join(path.dirname(process.env.TEST_SESSION),engine+'.png')});
    for(const [width,height] of [[320,568],[375,650],[844,390],[430,880]]){
      await p.setViewportSize({width,height});
      assert.equal(await p.evaluate(()=>document.body.scrollWidth),width);
    }
    Object.assign(mock,{source:'YouTube',allow:true,canVolume:false,help:'Autoriza el navegador.'});
    await p.evaluate(()=>refresh());
    await p.waitForSelector('#allow');
    assert.equal(await p.isDisabled('#level'),true);
    assert.deepEqual(errors,[]);
    console.log(engine+' pairing, touch, slider, permission and sizes OK');
  }finally{await browser.close()}
}
(async()=>{
  await mobile('webkit',process.env.WEBKIT_BIN);
  await mobile('chromium',process.env.CHROMIUM_BIN);
  await verify();
})().catch(e=>{console.error(e);process.exitCode=1});
