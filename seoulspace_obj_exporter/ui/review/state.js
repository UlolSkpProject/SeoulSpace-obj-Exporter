(function (global) {
  'use strict';

  var app = global.ObjHelper = global.ObjHelper || {};
  app.state = {
    payload: null,
    scanToken: null,
    selectionRevision: 0,
    selectionTimer: null,
    selectionPending: false,
    selectionEnabled: false,
    exportPending: false,
    activeSettingsPage: null,
    activeRootRole: null,
    rootGroups: { options: [], selected: {} },
    currentExportOptions: null,
    currentFloorNames: null,
    currentExcludedElements: null,
    defaultExportOptions: null,
    defaultFloorNames: null,
    defaultExcludedElements: null,
    matchTypes: []
  };

  app.clone = function (value) {
    return value == null ? value : JSON.parse(JSON.stringify(value));
  };

  app.setText = function (id, value) {
    var element = document.getElementById(id);
    if (element) element.textContent = value;
  };

  app.showNotice = function (message, tone) {
    var notice = document.getElementById('notice');
    notice.textContent = message || '';
    notice.className = 'notice' + (tone === 'info' ? ' info' : '');
  };

  app.clearNotice = function () {
    var notice = document.getElementById('notice');
    notice.textContent = '';
    notice.className = 'notice hidden';
  };

  app.setExportEnabled = function (enabled) {
    var state = app.state;
    var blocked = !enabled || state.selectionPending || state.exportPending;
    document.getElementById('export-button').disabled = blocked;
    document.getElementById('refresh-button').disabled = state.exportPending;
    document.getElementById('settings-button').disabled = state.exportPending;
    document.getElementById('close-button').disabled = state.exportPending;
    document.querySelectorAll('[data-root-picker-role]').forEach(function (button) {
      button.disabled = state.exportPending;
    });
  };

  global.showError = function (message) {
    app.state.exportPending = false;
    app.state.selectionPending = false;
    app.setExportEnabled(app.state.selectionEnabled);
    app.showNotice(message, 'error');
  };

  global.exportCancelled = function (message) {
    app.state.exportPending = false;
    app.setExportEnabled(app.state.selectionEnabled);
    if (message) app.showNotice(message, 'info');
  };
}(window));
