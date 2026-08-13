'use strict';

var assert = require('assert');
global.window = global;
global.document = {
  getElementById: function () { return { disabled: false, textContent: '', className: '', classList: { toggle: function () {} } }; },
  querySelectorAll: function () { return [{ checked: true, disabled: false, value: 'node-a' }]; }
};
global.sketchup = {
  resolveSelection: function (token, revision, ids) {
    global.lastResolutionCall = [token, revision, ids];
  }
};

require('../../seoulspace_obj_exporter/ui/review/state.js');
require('../../seoulspace_obj_exporter/ui/review/bridge.js');
require('../../seoulspace_obj_exporter/ui/review/settings.js');

ObjHelper.state.scanToken = 'scan-2';
ObjHelper.state.selectionRevision = 3;
assert.strictEqual(ObjHelper.shouldApplySelectionResolution({ scan_token: 'scan-2', revision: 3 }), true);
assert.strictEqual(ObjHelper.shouldApplySelectionResolution({ scan_token: 'scan-1', revision: 3 }), false);
assert.strictEqual(ObjHelper.shouldApplySelectionResolution({ scan_token: 'scan-2', revision: 2 }), false);

var originalSetTimeout = global.setTimeout;
var exportEnabledCalls = [];
ObjHelper.setExportEnabled = function (enabled) { exportEnabledCalls.push(enabled); };
global.setTimeout = function (callback) { callback(); return 1; };
ObjHelper.scheduleSelectionResolution();
assert.strictEqual(ObjHelper.state.selectionPending, true);
assert.strictEqual(exportEnabledCalls[exportEnabledCalls.length - 1], false);
assert.deepStrictEqual(global.lastResolutionCall, ['scan-2', 4, ['node-a']]);
global.setTimeout = originalSetTimeout;

var rawRule = { value: '  POI ', match_type: 'contains', enabled: true };
var groupPayload = ObjHelper.rawSettingsPayload('groups', {
  groupAliases: { rm: [rawRule] },
  floorNames: { rm_ground: { values: ['1F RM'], selected: '1F RM' } }
});
assert.strictEqual(groupPayload.group_aliases.rm[0].value, '  POI ');
assert.strictEqual(groupPayload.floor_names.rm_ground.selected, '1F RM');

console.log('review_modules_test: ok');
