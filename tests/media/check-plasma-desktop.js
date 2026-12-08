const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const script = fs.readFileSync(process.argv[2], 'utf8');
const prefix = 'org.kde.plasma.';
function makePanel(names, location = 'bottom') {
    let counter = 0;
    const list = [];
    function add(type) {
        const w = {id: ++counter, type, values: {}, writeConfig(k,v){this.values[k]=v;}, reloadConfig(){},
            remove(){list.splice(list.indexOf(this),1);}};
        Object.defineProperty(w,'index',{get(){return list.indexOf(w);},set(i){list.splice(list.indexOf(w),1);list.splice(i,0,w);}});
        list.push(w); return w;
    }
    names.forEach(n => add(prefix+n));
    return {location,list, get widgetIds(){return list.map(w=>w.id);}, widgetById(id){return list.find(w=>w.id===id);}, addWidget:add, reloadConfig(){}};
}
const p = makePanel(['kickoff','pager','icontasks','marginsseparator','systemtray','digitalclock','showdesktop']);
const custom = makePanel(['kickoff','icontasks','systemtray','digitalclock','custom']);
const top = makePanel(['kickoff','icontasks','systemtray','digitalclock'],'top');
const tasks = p.list[2]; tasks.values.launchers = ['applications:firefox.desktop'];
const ctx = {panels:()=>[p,custom,top],knownWidgetTypes:[prefix+'panelspacer']};
vm.runInNewContext(script,ctx); vm.runInNewContext(script,ctx);
assert.deepEqual(p.list.map(w=>w.type.slice(prefix.length)),['panelspacer','kickoff','icontasks','panelspacer','pager','marginsseparator','systemtray','digitalclock','showdesktop']);
assert.equal(p.floating,true); assert.equal(p.opacity,'adaptive'); assert.equal(p.lengthMode,'fill'); assert.equal(p.alignment,'center');
assert.equal(tasks.values.fill,false); assert.deepEqual(tasks.values.launchers,['applications:firefox.desktop']);
assert.equal(p.list[0].values.expanding,true); assert.equal(p.list[3].values.expanding,true);
assert.equal(custom.list.length,5); assert.equal(top.list.length,4); assert.equal(custom.floating,undefined);
console.log('OK: layout nativo simulado, favoritos preservados e idempotencia.');
