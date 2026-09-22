(function (global) {
  'use strict';

  var app = global.ObjHelper;
  var ROOT_LABELS = {
    bounding_box: 'Bounding Box',
    modeling: '모델링',
    rm: 'RM'
  };

  function closeRootPicker() {
    var modal = document.getElementById('root-group-modal');
    if (modal.classList.contains('hidden')) return;

    modal.classList.add('hidden');
    document.body.classList.remove('modal-open');

    var role = app.state.activeRootRole;
    app.state.activeRootRole = null;
    var returnButton = role && document.querySelector('[data-root-picker-role="' + role + '"]');
    if (returnButton && !returnButton.disabled) returnButton.focus();
  }

  function openRootPicker(role) {
    if (app.state.exportPending) return;

    var rootGroups = app.state.rootGroups || { options: [], selected: {} };
    var options = rootGroups.options || [];
    var selectedId = rootGroups.selected && rootGroups.selected[role];
    var container = document.getElementById('root-group-options');

    app.state.activeRootRole = role;
    app.setText('root-group-title', (ROOT_LABELS[role] || 'Group') + ' Group 선택');
    document.getElementById('root-group-error').textContent = '';
    container.innerHTML = '';

    if (!options.length) {
      var empty = document.createElement('div');
      empty.className = 'root-group-empty';
      empty.textContent = 'Outliner 최상위 Group이 없습니다.';
      container.appendChild(empty);
    } else {
      options.forEach(function (item) {
        var button = document.createElement('button');
        button.type = 'button';
        button.className = 'root-group-option';
        button.dataset.rootGroupId = item.id;
        if (String(item.id) === String(selectedId || '')) button.classList.add('selected');

        var name = document.createElement('span');
        name.textContent = item.name;

        var status = document.createElement('span');
        status.className = 'root-group-option-status';
        status.textContent = button.classList.contains('selected') ? '선택됨' : '';

        button.appendChild(name);
        button.appendChild(status);
        container.appendChild(button);
      });
    }

    document.getElementById('root-group-clear-button').disabled = !selectedId;
    document.getElementById('root-group-modal').classList.remove('hidden');
    document.body.classList.add('modal-open');

    var first = container.querySelector('.root-group-option.selected') ||
      container.querySelector('.root-group-option');
    (first || document.getElementById('root-group-done-button')).focus();
  }

  document.addEventListener('DOMContentLoaded', function () {
    app.initializeSettings();

    document.querySelectorAll('[data-root-picker-role]').forEach(function (button) {
      button.addEventListener('click', function () {
        openRootPicker(button.dataset.rootPickerRole);
      });
    });

    document.getElementById('root-group-options').addEventListener('click', function (event) {
      var option = event.target.closest('.root-group-option');
      if (!option || !app.state.activeRootRole) return;

      var role = app.state.activeRootRole;
      var id = option.dataset.rootGroupId;
      closeRootPicker();
      app.selectRootGroup(role, id);
    });

    document.getElementById('root-group-clear-button').addEventListener('click', function () {
      if (!app.state.activeRootRole) return;

      var role = app.state.activeRootRole;
      closeRootPicker();
      app.selectRootGroup(role, '');
    });

    document.getElementById('root-group-close-button').addEventListener('click', closeRootPicker);
    document.getElementById('root-group-done-button').addEventListener('click', closeRootPicker);
    document.getElementById('root-group-modal').addEventListener('click', function (event) {
      if (event.target === event.currentTarget) closeRootPicker();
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

    document.addEventListener('keydown', function (event) {
      if (event.key === 'Escape' && !document.getElementById('root-group-modal').classList.contains('hidden')) {
        event.preventDefault();
        closeRootPicker();
      }
    });

    sketchup.domReady();
  });

  document.addEventListener('dragstart', function (event) {
    if (!event.target.closest('.notice, .candidate-path')) event.preventDefault();
  });
}(window));
