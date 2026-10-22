(function (global) {
  'use strict';

  var app = global.ObjHelper;
  var DEFAULT_FLOOR_CONFIG = [
    { key: 'modeling', label: '모델링', floors: [
      { key: 'modeling_ground', label: '지상', placeholder: '예: F01' },
      { key: 'modeling_basement', label: '지하', placeholder: '예: B01' }
    ] },
    { key: 'rm', label: 'RM', floors: [
      { key: 'rm_ground', label: '지상', placeholder: '예: 01F RM' },
      { key: 'rm_basement', label: '지하', placeholder: '예: B01 RM' }
    ] }
  ];

  var SPECIAL_FLOORS = [
    { kind: 'lobby', rows: [
      { key: 'modeling_lobby', label: '모델링', placeholder: '예: LB' },
      { key: 'rm_lobby', label: 'RM', placeholder: '예: 로비층' }
    ] },
    { kind: 'roof', rows: [
      { key: 'modeling_roof', label: '모델링', placeholder: '예: RF' },
      { key: 'rm_roof', label: 'RM', placeholder: '예: 옥상' }
    ] }
  ];

  function floorConfig() {
    return app.state.payload && app.state.payload.floor_setting_sections || DEFAULT_FLOOR_CONFIG;
  }

  function matchSelect(className) {
    var select = document.createElement('select');
    select.className = className;
    app.state.matchTypes.forEach(function (type) {
      var option = document.createElement('option');
      option.value = type.value;
      option.textContent = type.label;
      select.appendChild(option);
    });
    return select;
  }

  function populateMatchSelect(select) {
    var selected = select.value;
    select.innerHTML = '';
    app.state.matchTypes.forEach(function (type) {
      var option = document.createElement('option');
      option.value = type.value;
      option.textContent = type.label;
      select.appendChild(option);
    });
    if (selected) select.value = selected;
  }

  function floorRow(config) {
    var row = document.createElement('div');
    row.className = 'floor-name-row compact';
    row.dataset.floorNameKind = config.key;

    var label = document.createElement('label');
    label.textContent = config.label;

    var combo = document.createElement('div');
    combo.className = 'floor-name-combo';

    var selectLine = document.createElement('div');
    selectLine.className = 'floor-name-select-line';
    selectLine.appendChild(document.createElement('select'));

    var remove = document.createElement('button');
    remove.type = 'button';
    remove.className = 'floor-name-remove-button';
    remove.textContent = '삭제';
    selectLine.appendChild(remove);

    var addLine = document.createElement('div');
    addLine.className = 'floor-name-add-line';

    var input = document.createElement('input');
    input.type = 'text';
    input.maxLength = 80;
    input.className = 'floor-name-input';
    input.placeholder = config.placeholder;

    var add = document.createElement('button');
    add.type = 'button';
    add.className = 'floor-name-add-button';
    add.textContent = '추가';

    addLine.appendChild(input);
    addLine.appendChild(add);
    combo.appendChild(selectLine);
    combo.appendChild(addLine);
    row.appendChild(label);
    row.appendChild(combo);
    return row;
  }

  function floorSection(config) {
    var row = document.createElement('div');
    row.className = 'alias-row floor-setting-section';

    var label = document.createElement('label');
    label.textContent = config.label;

    var combo = document.createElement('div');
    combo.className = 'alias-combo';

    var block = document.createElement('div');
    block.className = 'floor-format-block';

    config.floors.forEach(function (floor) {
      block.appendChild(floorRow(floor));
    });

    combo.appendChild(block);
    row.appendChild(label);
    row.appendChild(combo);
    return row;
  }

  function buildFloorSettings() {
    var fields = document.getElementById('floor-settings-fields');
    fields.innerHTML = '';
    floorConfig().forEach(function (config) {
      fields.appendChild(floorSection(config));
    });
    SPECIAL_FLOORS.forEach(function (config) {
      var container = document.getElementById('floor-' + config.kind + '-names');
      container.innerHTML = '';
      config.rows.forEach(function (row) { container.appendChild(floorRow(row)); });
    });
  }

  function populateOptions(options) {
    document.getElementById('option-triangulated-faces').checked = options.triangulated_faces === true;
    document.getElementById('option-doublesided-faces').checked = options.doublesided_faces === true;
    document.getElementById('option-edges').checked = options.edges === true;
    document.getElementById('option-texture-maps').checked = options.texture_maps === true;
    document.getElementById('option-swap-yz').checked = options.swap_yz === true;
    document.getElementById('option-units').value = options.units;
  }

  function exclusionRuleItem(rule) {
    var item = document.createElement('div');
    item.className = 'excluded-rule-row';

    var enabled = document.createElement('input');
    enabled.type = 'checkbox';
    enabled.className = 'excluded-rule-enabled';
    enabled.checked = rule.enabled === true;

    var value = document.createElement('input');
    value.type = 'text';
    value.maxLength = 80;
    value.className = 'excluded-rule-value';
    value.value = rule.value;

    var select = matchSelect('excluded-rule-match-type');
    select.value = rule.match_type;

    var remove = document.createElement('button');
    remove.type = 'button';
    remove.className = 'excluded-rule-remove';
    remove.textContent = '삭제';
    remove.addEventListener('click', function () { item.remove(); });

    item.appendChild(enabled);
    item.appendChild(value);
    item.appendChild(select);
    item.appendChild(remove);
    return item;
  }

  function floorNameRow(kind) {
    return document.querySelector('.floor-name-row[data-floor-name-kind="' + kind + '"]');
  }

  function renderFloorSelect(kind, setting, selected) {
    var row = floorNameRow(kind);
    if (!row) return;

    var select = row.querySelector('select');
    select.innerHTML = '';
    (setting.values || []).forEach(function (name) {
      var option = document.createElement('option');
      option.value = name;
      option.textContent = name;
      select.appendChild(option);
    });
    select.value = selected || setting.selected;
    row.querySelector('.floor-name-remove-button').disabled = select.options.length <= 1;
  }

  function renderSpecialFloors(special) {
    special = special || {};
    document.getElementById('floor-lobby-enabled').checked = special.lobby_enabled === true;
    document.getElementById('floor-roof-enabled').checked = special.roof_enabled === true;
    var mode = special.lobby_mode === 'first' ? 'first' : 'separate';
    document.querySelector('input[name="floor-lobby-mode"][value="' + mode + '"]').checked = true;
    document.getElementById('floor-roof-number').value = String(special.roof_floor == null ? 1 : special.roof_floor);
    syncSpecialFloorVisibility();
  }

  function syncSpecialFloorVisibility() {
    ['lobby', 'roof'].forEach(function (kind) {
      var enabled = document.getElementById('floor-' + kind + '-enabled').checked;
      document.getElementById('floor-' + kind + '-options').classList.toggle('hidden', !enabled);
    });
  }

  function renderFloors(floors) {
    Object.keys(floors || {}).forEach(function (kind) {
      if (kind !== 'special') renderFloorSelect(kind, floors[kind]);
    });
    renderSpecialFloors(floors && floors.special);
  }

  function normalizeRoofNumber() {
    var input = document.getElementById('floor-roof-number');
    var value = Number(input.value);
    if (input.value === '' || !Number.isFinite(value)) value = 1;
    input.value = String(Math.max(0, Math.min(100, Math.trunc(value))));
  }

  function readFloors() {
    var result = {};
    Object.keys(app.state.currentFloorNames || {}).forEach(function (kind) {
      var row = floorNameRow(kind);
      if (!row) return;
      var select = row.querySelector('select');
      result[kind] = {
        values: Array.prototype.map.call(select.options, function (option) { return option.value; }),
        selected: select.value
      };
    });
    result.special = {
      lobby_enabled: document.getElementById('floor-lobby-enabled').checked,
      lobby_mode: document.querySelector('input[name="floor-lobby-mode"]:checked').value,
      roof_enabled: document.getElementById('floor-roof-enabled').checked,
      roof_floor: Number(document.getElementById('floor-roof-number').value)
    };
    return result;
  }

  function addFloor(row) {
    var input = row.querySelector('.floor-name-input');
    var value = input.value.trim();
    var special = /_(lobby|roof)$/.test(row.dataset.floorNameKind);
    if (!value || (!special && !/\d+/.test(value))) return;

    var select = row.querySelector('select');
    var values = Array.prototype.map.call(select.options, function (option) { return option.value; });
    if (values.indexOf(value) < 0) values.push(value);
    renderFloorSelect(row.dataset.floorNameKind, { values: values, selected: value }, value);
    input.value = '';
    input.focus();
  }

  function removeFloor(row) {
    var select = row.querySelector('select');
    if (select.options.length <= 1) return;

    var values = Array.prototype.map.call(select.options, function (option) { return option.value; })
      .filter(function (value) { return value !== select.value; });
    renderFloorSelect(row.dataset.floorNameKind, { values: values, selected: values[0] });
  }

  function renderExclusions(rules) {
    var list = document.getElementById('excluded-rule-list');
    list.innerHTML = '';
    (rules || []).forEach(function (rule) { list.appendChild(exclusionRuleItem(rule)); });
    if (!list.children.length) {
      var empty = document.createElement('div');
      empty.className = 'excluded-rule-empty';
      empty.textContent = '등록된 제외 규칙이 없습니다.';
      list.appendChild(empty);
    }
  }

  function readExclusions() {
    return Array.prototype.map.call(document.querySelectorAll('.excluded-rule-row'), function (item) {
      return {
        value: item.querySelector('.excluded-rule-value').value,
        match_type: item.querySelector('.excluded-rule-match-type').value,
        enabled: item.querySelector('.excluded-rule-enabled').checked
      };
    });
  }

  function addExclusion() {
    var input = document.getElementById('excluded-element-input');
    var select = document.getElementById('excluded-match-type');
    if (!input.value) return;

    var rules = readExclusions();
    rules.push({ value: input.value, match_type: select.value, enabled: true });
    renderExclusions(rules);
    input.value = '';
    input.focus();
  }

  function readOptions() {
    return {
      units: document.getElementById('option-units').value,
      triangulated_faces: document.getElementById('option-triangulated-faces').checked,
      doublesided_faces: document.getElementById('option-doublesided-faces').checked,
      edges: document.getElementById('option-edges').checked,
      texture_maps: document.getElementById('option-texture-maps').checked,
      swap_yz: document.getElementById('option-swap-yz').checked
    };
  }

  function setBackgroundInert(inert) {
    ['.header', '#notice', 'main', '.footer'].forEach(function (selector) {
      var element = document.querySelector(selector);
      if (!element) return;
      element.style.pointerEvents = inert ? 'none' : '';
      if (inert) element.setAttribute('aria-hidden', 'true');
      else element.removeAttribute('aria-hidden');
    });
    document.body.classList.toggle('modal-open', inert);
  }

  function showMenu() {
    app.state.activeSettingsPage = null;
    app.setText('options-title', '설정');
    document.getElementById('settings-menu').classList.remove('hidden');
    document.querySelectorAll('.settings-page').forEach(function (page) { page.classList.add('hidden'); });
    document.getElementById('options-back-button').classList.add('hidden');
    document.getElementById('options-reset-button').classList.add('hidden');
    document.getElementById('options-apply-button').classList.add('hidden');
  }

  function showPage(name) {
    var titles = { export: '내보내기 옵션', floors: '층 이름 설정', exclusions: '제외 요소 설정' };
    app.state.activeSettingsPage = name;
    app.setText('options-title', titles[name]);
    document.getElementById('settings-menu').classList.add('hidden');
    document.querySelectorAll('.settings-page').forEach(function (page) { page.classList.add('hidden'); });
    document.getElementById('settings-page-' + name).classList.remove('hidden');
    document.getElementById('options-back-button').classList.remove('hidden');
    document.getElementById('options-reset-button').classList.remove('hidden');
    document.getElementById('options-apply-button').classList.remove('hidden');
  }

  function openModal() {
    app.populateSettings();
    showMenu();
    document.getElementById('options-modal').classList.remove('hidden');
    setBackgroundInert(true);
  }

  function closeModal() {
    document.getElementById('options-modal').classList.add('hidden');
    setBackgroundInert(false);
  }

  function resetPage() {
    var state = app.state;
    if (state.activeSettingsPage === 'export') populateOptions(state.defaultExportOptions);
    if (state.activeSettingsPage === 'floors') renderFloors(state.defaultFloorNames);
    if (state.activeSettingsPage === 'exclusions') renderExclusions(state.defaultExcludedElements);
  }

  function applyPage() {
    var page = app.state.activeSettingsPage;
    if (page === 'floors') normalizeRoofNumber();
    var payload = app.rawSettingsPayload(page, {
      exportOptions: readOptions(),
      floorNames: readFloors(),
      excludedElements: readExclusions()
    });
    if (payload) {
      app.state.exportPending = true;
      app.setExportEnabled(false);
      app.updateSettings(page, payload);
    }
    closeModal();
  }

  app.rawSettingsPayload = function (page, values) {
    if (page === 'export') return values.exportOptions;
    if (page === 'floors') return { floor_names: values.floorNames };
    if (page === 'exclusions') return { excluded_elements: values.excludedElements };
    return null;
  };

  app.openSettingsPage = function (name) {
    app.populateSettings();
    document.getElementById('options-modal').classList.remove('hidden');
    setBackgroundInert(true);
    showPage(name);
  };

  app.populateSettings = function () {
    var state = app.state;
    buildFloorSettings();
    populateOptions(state.currentExportOptions || {});
    renderFloors(state.currentFloorNames || {});
    renderExclusions(state.currentExcludedElements || []);
    populateMatchSelect(document.getElementById('excluded-match-type'));
  };

  app.initializeSettings = function () {
    document.getElementById('floor-roof-number').addEventListener('change', normalizeRoofNumber);
    document.getElementById('floor-lobby-enabled').addEventListener('change', syncSpecialFloorVisibility);
    document.getElementById('floor-roof-enabled').addEventListener('change', syncSpecialFloorVisibility);

    document.getElementById('settings-button').addEventListener('click', openModal);
    document.getElementById('options-close-button').addEventListener('click', closeModal);
    document.getElementById('options-cancel-button').addEventListener('click', closeModal);
    document.getElementById('options-back-button').addEventListener('click', showMenu);
    document.getElementById('options-reset-button').addEventListener('click', resetPage);
    document.getElementById('options-apply-button').addEventListener('click', applyPage);

    document.querySelectorAll('[data-settings-page]').forEach(function (button) {
      button.addEventListener('click', function () { showPage(button.dataset.settingsPage); });
    });

    document.getElementById('settings-page-floors').addEventListener('click', function (event) {
      if (event.target.classList.contains('floor-name-add-button')) {
        addFloor(event.target.closest('.floor-name-row'));
      }
      if (event.target.classList.contains('floor-name-remove-button')) {
        removeFloor(event.target.closest('.floor-name-row'));
      }
    });

    document.getElementById('settings-page-floors').addEventListener('keydown', function (event) {
      if (event.key === 'Enter' && event.target.classList.contains('floor-name-input')) {
        event.preventDefault();
        addFloor(event.target.closest('.floor-name-row'));
      }
    });

    document.getElementById('excluded-element-add-button').addEventListener('click', addExclusion);
    document.getElementById('excluded-element-input').addEventListener('keydown', function (event) {
      if (event.key === 'Enter') {
        event.preventDefault();
        addExclusion();
      }
    });

    document.getElementById('options-modal').addEventListener('click', function (event) {
      if (event.target === event.currentTarget) closeModal();
    });

    document.addEventListener('keydown', function (event) {
      if (event.key !== 'Escape' || document.getElementById('options-modal').classList.contains('hidden')) return;
      if (app.state.activeSettingsPage) showMenu(); else closeModal();
    });
  };
}(window));
