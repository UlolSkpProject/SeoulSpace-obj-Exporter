(function (global) {
  'use strict';

  var app = global.ObjHelper;

  document.addEventListener('DOMContentLoaded', function () {
    app.initializeSettings();
    document.querySelectorAll('[data-root-role]').forEach(function (select) {
      select.addEventListener('change', function () {
        app.selectRootGroup(select.dataset.rootRole, select.value);
      });
    });
    document.querySelectorAll('[data-toggle-kind]').forEach(function (button) {
      button.addEventListener('click', function () { app.toggleKind(button.dataset.toggleKind); });
    });
    document.getElementById('refresh-button').addEventListener('click', function () {
      app.state.exportPending = true;
      app.setExportEnabled(false);
      sketchup.refreshScan();
    });
    document.getElementById('close-button').addEventListener('click', function () { sketchup.closeDialog(); });
    document.getElementById('export-button').addEventListener('click', app.startExport);
    sketchup.domReady();
  });

  document.addEventListener('dragstart', function (event) {
    if (!event.target.closest('.notice, .candidate-path')) event.preventDefault();
  });
}(window));
