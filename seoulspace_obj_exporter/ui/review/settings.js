(function (global) {
  'use strict';

  var app = global.ObjHelper;
  var DEFAULT_GROUP_CONFIG = [
    { key: 'bounding_box', label: 'BoundingBox', floors: [] },
    { key: 'modeling', label: '모델링', floors: [
      { key: 'modeling_ground', label: '지상', placeholder: '예: F01' },
      { key: 'modeling_basement', label: '지하', placeholder: '예: B01' }
    ] },
    { key: 'rm', label: 'RM', floors: [
      { key: 'rm_ground', label: '지상', placeholder: '예: 01F RM' },
      { key: 'rm_basement', label: '지하', placeholder: '예: B01 RM' }
    ] }
  ];

  function groupConfig() {
    return app.state.payload && app.state.payload.group_setting_sections || DEFAULT_GROUP_CONFIG;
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

  function groupRow(config) {
    var row = document.createElement('div');
    row.className = 'alias-row';
    row.dataset.aliasKind = config.key;
    var label = document.createElement('label');
    label.textContent = config.label;
    var combo = document.createElement('div');
    combo.className = 'alias-combo';
    var list = document.createElement('ul');
    list.className = 'alias-rule-list';
    combo.appendChild(list);
    var addLine = document.createElement('div');
    addLine.className = 'alias-add-line';
    var input = document.createElement('input');
    input.type = 'text';
    input.maxLength = 80;
    input.className = 'alias-input';
    input.placeholder = '새 그룹명 입력';
    var select = matchSelect('alias-match-type');
    var add = document.createElement('button');
    add.type = 'button';
    add.className = 'alias-add-button';
    add.textContent = '추가';
    addLine.appendChild(input);
    addLine.appendChild(select);
    addLine.appendChild(add);
    combo.appendChild(addLine);
    if (config.floors.length) {
      var block = document.createElement('div');
      block.className = 'floor-format-block';
      var title = document.createElement('div');
      title.className = 'floor-format-title';
      title.textContent = '층 형식';
      block.appendChild(title);
      config.floors.forEach(function (floor) { block.appendChild(floorRow(floor)); });
      combo.appendChild(block);
    }
    row.appendChild(label);
    row.appendChild(combo);
    return row;
  }

  function buildGroupSettings() {
    var fields = document.getElementById('group-settings-fields');
    fields.innerHTML = '';
    groupConfig().forEach(function (config) { fields.appendChild(groupRow(config)); });
  }

  function populateOptions(options) {
    document.getElementById('option-triangulated-faces').checked = options.triangulated_faces === true;
    document.getElementById('option-doublesided-faces').checked = options.doublesided_faces === true;
    document.getElementById('option-edges').checked = options.edges === true;
    document.getElementById('option-texture-maps').checked = options.texture_maps === true;
    document.getElementById('option-swap-yz').checked = options.swap_yz === true;
    document.getElementById('option-units').value = options.units;
  }

  function ruleItem(rule, prefix) {
    var item = document.createElement(prefix === 'alias' ? 'li' : 'div');
    item.className = prefix + '-rule-' + (prefix === 'alias' ? 'item' : 'row');
    var enabled = document.createElement('input');
    enabled.type = 'checkbox';
    enabled.className = prefix + '-rule-enabled';
    enabled.checked = rule.enabled === true;
    var value = document.createElement('input');
    value.type = 'text';
    value.maxLength = 80;
    value.className = prefix + '-rule-value';
    value.value = rule.value;
    var select = matchSelect(prefix + '-rule-match-type');
    select.value = rule.match_type;
    var remove = document.createElement('button');
    remove.type = 'button';
    remove.className = prefix + '-rule-remove';
    remove.textContent = '삭제';
    remove.addEventListener('click', function () { item.remove(); });
    item.appendChild(enabled);
    item.appendChild(value);
    item.appendChild(select);
    item.appendChild(remove);
    return item;
  }

  function aliasRow(kind) {
    return document.querySelector('.alias-row[data-alias-kind="' + kind + '"]');
  }

  function renderAliases(aliases) {
    groupConfig().forEach(function (config) {
      var list = aliasRow(config.key).querySelector('.alias-rule-list');
      list.innerHTML = '';
      (aliases[config.key] || []).forEach(function (rule) { list.appendChild(ruleItem(rule, 'alias')); });
      if (!list.children.length) {
        var empty = document.createElement('li');
        empty.className = 'alias-rule-empty';
        empty.textContent = '등록된 그룹명 규칙이 없습니다.';
        list.appendChild(empty);
      }
    });
  }

  function readRuleItems(container, prefix) {
    return Array.prototype.map.call(container.querySelectorAll('.' + prefix + '-rule-' + (prefix === 'alias' ? 'item' : 'row')), function (item) {
      return {
        value: item.querySelector('.' + prefix + '-rule-value').value,
        match_type: item.querySelector('.' + prefix + '-rule-match-type').value,
        enabled: item.querySelector('.' + prefix + '-rule-enabled').checked
      };
    });
  }

  function readAliases() {
    var result = {};
    groupConfig().forEach(function (config) { result[config.key] = readRuleItems(aliasRow(config.key), 'alias'); });
    return result;
  }

  function floorNameRow(kind) {
    return document.querySelector('.floor-name-row[data-floor-name-kind="' + kind + '"]');
  }

  function renderFloorSelect(kind, setting, selected) {
    var row = floorNameRow(kind);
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

  function renderFloors(floors) {
    Object.keys(floors).forEach(function (kind) { renderFloorSelect(kind, floors[kind]); });
  }

  function readFloors() {
    var result = {};
    Object.keys(app.state.currentFloorNames || {}).forEach(function (kind) {
      var select = floorNameRow(kind).querySelector('select');
      result[kind] = {
        values: Array.prototype.map.call(select.options, function (option) { return option.value; }),
        selected: select.value
      };
    });
    return result;
  }

  function addFloor(row) {
    var input = row.querySelector('.floor-name-input');
    if (!input.value || !/\d+/.test(input.value)) return;
    var select = row.querySelector('select');
    var values = Array.prototype.map.call(select.options, function (option) { return option.value; });
    values.push(input.value);
    renderFloorSelect(row.dataset.floorNameKind, { values: values, selected: input.value }, input.value);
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
    (rules || []).forEach(function (rule) { list.appendChild(ruleItem(rule, 'excluded')); });
    if (!list.children.length) {
      var empty = document.createElement('div');
      empty.className = 'excluded-rule-empty';
      empty.textContent = '등록된 제외 규칙이 없습니다.';
      list.appendChild(empty);
    }
  }

  function readExclusions() {
    return readRuleItems(document.getElementById('excluded-rule-list'), 'excluded');
  }

  function addRule(row, kind) {
    var prefix = kind === 'alias' ? 'alias' : 'excluded';
    var input = kind === 'alias' ? row.querySelector('.alias-input') : document.getElementById('excluded-element-input');
    var select = kind === 'alias' ? row.querySelector('.alias-match-type') : document.getElementById('excluded-match-type');
    if (!input.value) return;
    var container = kind === 'alias' ? row.querySelector('.alias-rule-list') : document.getElementById('excluded-rule-list');
    var rules = readRuleItems(container, prefix);
    rules.push({ value: input.value, match_type: select.value, enabled: true });
    if (kind === 'alias') {
      var aliases = readAliases();
      aliases[row.dataset.aliasKind] = rules;
      renderAliases(aliases);
    } else {
      renderExclusions(rules);
    }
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
    app.setText('options-title', 'Settings');
    document.getElementById('settings-menu').classList.remove('hidden');
    document.querySelectorAll('.settings-page').forEach(function (page) { page.classList.add('hidden'); });
    document.getElementById('options-back-button').classList.add('hidden');
    document.getElementById('options-reset-button').classList.add('hidden');
    document.getElementById('options-apply-button').classList.add('hidden');
  }

  function showPage(name) {
    var titles = { export: '내보내기 옵션', groups: '그룹명 설정', exclusions: '제외 요소 설정' };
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
    if (state.activeSettingsPage === 'groups') {
      renderAliases(state.defaultGroupAliases);
      renderFloors(state.defaultFloorNames);
    }
    if (state.activeSettingsPage === 'exclusions') renderExclusions(state.defaultExcludedElements);
  }

  function applyPage() {
    var page = app.state.activeSettingsPage;
    var payload = app.rawSettingsPayload(page, {
      exportOptions: readOptions(),
      groupAliases: readAliases(),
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
    if (page === 'groups') return { group_aliases: values.groupAliases, floor_names: values.floorNames };
    if (page === 'exclusions') return { excluded_elements: values.excludedElements };
    return null;
  };

  app.populateSettings = function () {
    var state = app.state;
    buildGroupSettings();
    populateOptions(state.currentExportOptions || {});
    renderAliases(state.currentGroupAliases || {});
    renderFloors(state.currentFloorNames || {});
    renderExclusions(state.currentExcludedElements || []);
    var excludedSelect = document.getElementById('excluded-match-type');
    populateMatchSelect(excludedSelect);
    document.querySelectorAll('.alias-match-type').forEach(populateMatchSelect);
  };

  app.initializeSettings = function () {
    document.getElementById('settings-button').addEventListener('click', openModal);
    document.getElementById('options-close-button').addEventListener('click', closeModal);
    document.getElementById('options-cancel-button').addEventListener('click', closeModal);
    document.getElementById('options-back-button').addEventListener('click', showMenu);
    document.getElementById('options-reset-button').addEventListener('click', resetPage);
    document.getElementById('options-apply-button').addEventListener('click', applyPage);
    document.querySelectorAll('[data-settings-page]').forEach(function (button) {
      button.addEventListener('click', function () { showPage(button.dataset.settingsPage); });
    });
    document.getElementById('group-settings-fields').addEventListener('click', function (event) {
      var row = event.target.closest('.alias-row');
      if (!row) return;
      if (event.target.classList.contains('alias-add-button')) addRule(row, 'alias');
      if (event.target.classList.contains('floor-name-add-button')) addFloor(event.target.closest('.floor-name-row'));
      if (event.target.classList.contains('floor-name-remove-button')) removeFloor(event.target.closest('.floor-name-row'));
    });
    document.getElementById('group-settings-fields').addEventListener('keydown', function (event) {
      if (event.key !== 'Enter') return;
      if (event.target.classList.contains('alias-input')) {
        event.preventDefault();
        addRule(event.target.closest('.alias-row'), 'alias');
      }
      if (event.target.classList.contains('floor-name-input')) {
        event.preventDefault();
        addFloor(event.target.closest('.floor-name-row'));
      }
    });
    document.getElementById('excluded-element-add-button').addEventListener('click', function () {
      addRule(document.getElementById('excluded-rule-list'), 'excluded');
    });
    document.getElementById('excluded-element-input').addEventListener('keydown', function (event) {
      if (event.key === 'Enter') { event.preventDefault(); addRule(null, 'excluded'); }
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
