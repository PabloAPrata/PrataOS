// Mock of the public Plasma scripting API; not a live Plasma test.
const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const script = fs.readFileSync(process.argv[2], 'utf8');
function widget(type, icon) {
    return {type, icon, reloads: 0,
        readConfig(key, fallback) { assert.equal(key, 'icon'); return this.icon ?? fallback; },
        writeConfig(key, value) { assert.equal(key, 'icon'); assert.deepEqual(Array.from(this.currentConfigGroup), ['General']); this.icon = value; },
        reloadConfig() { this.reloads++; }};
}
const items = [widget('org.kde.plasma.kickoff', undefined), widget('org.kde.plasma.kickoff', 'start-here-kde'),
    widget('org.kde.plasma.kickoff', 'start-here-kde-symbolic'), widget('org.kde.plasma.kickoff', '/custom.svg'),
    widget('org.kde.plasma.kickoff', ''), widget('org.kde.plasma.icontasks', 'start-here-kde'), null];
const panel = {widgetIds: items.map((_, i) => i), widgetById: i => items[i]};
const context = {panels: () => [panel]};
vm.runInNewContext(script, context);
vm.runInNewContext(script, context);
for (const i of [0, 1, 2]) { assert.equal(items[i].icon, 'prata-launcher-symbolic'); assert.equal(items[i].reloads, 1); }
assert.equal(items[3].icon, '/custom.svg'); assert.equal(items[4].icon, ''); assert.equal(items[5].icon, 'start-here-kde');
for (const i of [3, 4, 5]) assert.equal(items[i].reloads, 0);
console.log('OK: JS simulado, padrao, preservacao e idempotencia.');

const wallpaperScript = fs.readFileSync(process.argv[3], 'utf8');
const wallpaper = 'file:///usr/share/wallpapers/PrataOS-Xenon-2.png';
function desktop(wallpaperPlugin, image) {
    return {
        wallpaperPlugin, image, reloads: 0,
        readConfig(key, fallback) {
            assert.equal(key, 'Image');
            return this.image ?? fallback;
        },
        writeConfig(key, value) {
            assert.equal(key, 'Image');
            assert.deepEqual(Array.from(this.currentConfigGroup), ['Wallpaper', 'org.kde.image', 'General']);
            this.image = value;
        },
        reloadConfig() { this.reloads++; }
    };
}
const desktops = [
    desktop('org.kde.image', undefined),
    desktop('org.kde.image', ''),
    desktop('org.kde.image', 'file:///home/user/custom.png'),
    desktop('org.kde.slideshow', undefined),
    desktop('org.kde.color', undefined),
];
for (let run = 0; run < 2; run++) {
    vm.runInNewContext(wallpaperScript, {desktops: () => desktops});
}
assert.deepEqual(desktops.map(item => item.image), [
    wallpaper, wallpaper, 'file:///home/user/custom.png', undefined, undefined,
]);
assert.deepEqual(desktops.map(item => item.reloads), [1, 1, 0, 0, 0]);
console.log('OK: papel de parede de fábrica, preservação de escolhas e reaplicação.');
