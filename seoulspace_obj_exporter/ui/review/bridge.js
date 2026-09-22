(function (global) {
  'use strict';

  var app = global.ObjHelper;

  function checkedIds() {
    return Array.prototype.reduce.call(document.querySelectorAll('.node-checkbox'), function (ids, input) {
      if (input.checked && !input.disabled) ids.push(input.value);
      return ids;
    }, []);
  }

  app.checkedIds = checkedIds;

  app.scheduleSelectionResolution = function () {
    var state = app.state;
    state.selectionRevision += 1;
    var revision = state.selectionRevision;
    state.selectionPending = true;
    app.setExportEnabled(false);
    if (state.selectionTimer) global.clearTimeout(state.selectionTimer);
    state.selectionTimer = global.setTimeout(function () {
      state.selectionTimer = null;
      if (typeof sketchup !== 'undefined' && sketchup.resolveSelection) {
        sketchup.resolveSelection(state.scanToken, revision, checkedIds());
      }
    }, 50);
  };

  app.selectRootGroup = function (role, entityId) {
    var state = app.state;
    if (state.exportPending) return;
    state.exportPending = true;
    state.selectionPending = false;
    if (state.selectionTimer) {
      global.clearTimeout(state.selectionTimer);
      state.selectionTimer = null;
    }
    app.clearNotice();
    app.setExportEnabled(false);
    if (typeof sketchup !== 'undefined' && sketchup.selectRootGroup) {
      sketchup.selectRootGroup(role, entityId || '');
    }
  };

  app.updateSettings = function (section, values) {
    if (typeof sketchup !== 'undefined' && sketchup.updateSettings) {
      sketchup.updateSettings(section, values);
    }
  };

  app.startExport = function () {
    var state = app.state;
    if (state.selectionPending || state.exportPending) return;
    state.exportPending = true;
    app.clearNotice();
    app.setExportEnabled(false);
    if (typeof sketchup !== 'undefined' && sketchup.startExport) {
      sketchup.startExport(state.scanToken, checkedIds());
    }
  };

  app.shouldApplySelectionResolution = function (payload) {
    var state = app.state;
    return !!payload && payload.scan_token === state.scanToken &&
      Number(payload.revision) === state.selectionRevision;
  };

  global.applySelectionResolution = function (payload) {
    var state = app.state;
    if (!app.shouldApplySelectionResolution(payload)) return;
    state.selectionPending = false;
    if (!payload.valid) {
      state.selectionEnabled = false;
      app.setExportEnabled(false);
      return;
    }

    var summary = payload.summary || {};
    app.setText('summary-bb', summary.bounding_box_count || 0);
    app.setText('summary-structure', summary.structure_count || 0);
    app.setText('summary-rm-zone', summary.rm_zone_count || 0);
    app.setText('summary-total', summary.total || 0);
    app.setText('selection-count', (payload.frontier_ids || []).length + '개 항목 선택됨');

    var rootSummaries = payload.root_summaries || {};
    document.querySelectorAll('.tree-node.root-node').forEach(function (node) {
      var summaryElement = node.querySelector('.selection-summary');
      if (!summaryElement) return;
      var total = Number(node.dataset.itemCount || 1);
      var selected = Number(rootSummaries[node.dataset.nodeId] || 0);
      summaryElement.textContent = total + '개 ' + node.dataset.itemNoun + ' 중 ' + selected + '개';
      var excluded = Number(node.dataset.excludedCount || 0);
      if (excluded > 0) summaryElement.textContent += ' (' + excluded + '개 제외)';
    });
    state.selectionEnabled = payload.export_enabled === true;
    app.setExportEnabled(state.selectionEnabled);
  };
}(window));
