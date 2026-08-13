var currentPayload = null;
var exportPending = false;
var currentExportOptions = null;
var currentGroupAliases = null;
var currentFloorNames = null;
var currentExcludedElements = null;
var activeSettingsPage = null;

var defaultExportOptions = {
  units: 'm',
  triangulated_faces: false,
  doublesided_faces: false,
  edges: false,
  texture_maps: true,
  swap_yz: true
};

var defaultGroupAliases = {
  bounding_box: [
    { value: 'BB', match_type: 'exact', enabled: true },
    { value: 'BoundingBox', match_type: 'exact', enabled: true }
  ],
  modeling: [
    { value: 'Modeling', match_type: 'exact', enabled: true },
    { value: '모델링', match_type: 'exact', enabled: true },
    { value: 'MD', match_type: 'exact', enabled: true }
  ],
  rm: [
    { value: 'RM', match_type: 'exact', enabled: true }
  ]
};

var defaultFloorNames = {
  modeling_ground: { values: ['1F', '01F', 'F01', '지상 1층'], selected: '1F' },
  modeling_basement: { values: ['B1', '01B', 'B01', '지하 1층'], selected: 'B1' },
  rm_ground: { values: ['1F', '01F', 'F01', '지상 1층', '1F RM', '01F RM', 'F01 RM', '지상 1층 RM'], selected: '1F' },
  rm_basement: { values: ['B1', '01B', 'B01', '지하 1층', 'B1 RM', '01B RM', 'B01 RM', '지하 1층 RM'], selected: 'B1' }
};

var defaultExcludedElements = [
  { value: 'POI', match_type: 'contains', enabled: true }
];

var exclusionMatchLabels = {
  exact: '완전 일치',
  contains: '포함',
  starts_with: '로 시작',
  ends_with: '로 끝'
};

function renderScan(payload) {
  currentPayload = payload;
  defaultExportOptions = normalizeExportOptions(payload.default_export_options || defaultExportOptions);
  defaultGroupAliases = normalizeGroupAliases(payload.default_group_aliases || defaultGroupAliases);
  defaultFloorNames = normalizeFloorNames(payload.default_floor_names || defaultFloorNames);
  defaultExcludedElements = normalizeExcludedElements(payload.default_excluded_elements || defaultExcludedElements);
  currentExportOptions = normalizeExportOptions(payload.export_options);
  currentGroupAliases = normalizeGroupAliases(payload.group_aliases);
  currentFloorNames = normalizeFloorNames(payload.floor_names);
  currentExcludedElements = normalizeExcludedElements(payload.excluded_elements);
  exportPending = false;
  setExportEnabled(true);
  clearNotice();

  var summary = payload.summary || {};
  setText('summary-bb', summary.bounding_box_count || 0);
  setText('summary-structure', summary.structure_count || 0);
  setText('summary-rm-floor', summary.rm_floor_count || 0);
  setText('summary-rm-zone', summary.rm_zone_count || 0);
  setText('summary-total', Number(summary.bounding_box_count || 0) + Number(summary.structure_count || 0) + Number(summary.rm_zone_count || 0));

  renderFlatCandidates('bounding-box-list', payload.bounding_boxes || [], 'bounding_box');
  renderFloorCandidates('structure-list', payload.structures || [], 'structure');
  renderFloorCandidates('rm-list', payload.rm_floors || [], 'rm');
  updateSelectionCount();
}

function renderFlatCandidates(containerId, candidates, kind) {
  var container = document.getElementById(containerId);
  container.innerHTML = '';
  if (!candidates.length) {
    container.appendChild(emptyRow('BB 그룹을 찾지 못했습니다.'));
    return;
  }
  candidates.forEach(function (candidate) {
    container.appendChild(candidateElement(candidate, kind));
  });
}

function renderFloorCandidates(containerId, candidates, kind) {
  var container = document.getElementById(containerId);
  container.innerHTML = '';
  if (!candidates.length) {
    container.appendChild(emptyRow(kind === 'rm' ? 'RM 층 그룹을 찾지 못했습니다.' : '구조물 층 그룹을 찾지 못했습니다.'));
    return;
  }

  sectionGroups(candidates).forEach(function (sectionGroup) {
    var sectionRow = document.createElement('div');
    sectionRow.className = 'floor-section-group';

    var section = document.createElement('div');
    section.className = 'floor-section-label';
    section.textContent = sectionGroup.label;

    var floors = document.createElement('div');
    floors.className = 'floor-section-floors';
    sectionGroup.floors.forEach(function (group) {
      var floorRow = document.createElement('div');
      floorRow.className = 'floor-entry';

      var floor = document.createElement('div');
      floor.className = 'floor-number';
      floor.textContent = group.floor.floor_label;

      var list = document.createElement('div');
      list.className = 'candidate-list';
      group.items.forEach(function (candidate) {
        list.appendChild(candidateElement(candidate, kind));
      });

      floorRow.appendChild(floor);
      floorRow.appendChild(list);
      floors.appendChild(floorRow);
    });

    sectionRow.appendChild(section);
    sectionRow.appendChild(floors);
    container.appendChild(sectionRow);
  });
}

function sectionGroups(candidates) {
  var sections = [];
  var bySection = {};
  candidates.forEach(function (candidate) {
    var sectionKey = candidate.floor.kind;
    if (!bySection[sectionKey]) {
      bySection[sectionKey] = {
        label: candidate.floor.section_label,
        floors: [],
        floorByKey: {}
      };
      sections.push(bySection[sectionKey]);
    }

    var section = bySection[sectionKey];
    var floorKey = candidate.floor.key;
    if (!section.floorByKey[floorKey]) {
      section.floorByKey[floorKey] = { floor: candidate.floor, items: [] };
      section.floors.push(section.floorByKey[floorKey]);
    }
    section.floorByKey[floorKey].items.push(candidate);
  });
  return sections;
}

function candidateElement(candidate, kind) {
  return treeNodeElement(candidate, kind, 0);
}

function treeNodeElement(item, kind, depth) {
  var children = item.children || [];
  var node = document.createElement('div');
  node.className = 'tree-node' + (depth === 0 ? ' root-node' : '');
  node.dataset.depth = depth;
  node.dataset.kind = kind;
  if (depth === 0) {
    node.dataset.itemCount = item.item_count === 0 ? 0 : (item.item_count || 1);
    node.dataset.itemNoun = kind === 'rm' ? '구역' : (kind === 'structure' ? '구조' : '요소');
  }

  var row = document.createElement('div');
  row.className = 'candidate-row';
  if (item.visible === false) row.classList.add('invisible-entity');
  if (item.excluded === true) row.classList.add('excluded-entity');
  row.style.paddingLeft = (6 + depth * 16) + 'px';

  var expander = document.createElement(children.length ? 'button' : 'span');
  expander.className = 'tree-expander' + (children.length ? '' : ' placeholder');
  if (children.length) {
    expander.type = 'button';
    expander.title = '하위 요소 펼치기';
  }

  var content = document.createElement('span');
  content.className = 'candidate-content';

  var path = document.createElement('span');
  path.className = 'candidate-path';
  path.textContent = item.path;
  path.title = item.path;

  var pills = document.createElement('span');
  pills.className = 'pills';
  pills.appendChild(entityTypePill(item));
  if (item.excluded === true) pills.appendChild(pill('제외', 'warning'));
  if (depth === 0 && (kind === 'rm' || kind === 'structure')) {
    var totalItems = Number(item.item_count === 0 ? 0 : (item.item_count || 1));
    var noun = kind === 'rm' ? '구역' : '구조';
    var summaryPill = pill(totalItems + '개 ' + noun + ' 중 ' + totalItems + '개', item.single_zone_fallback ? 'warning' : '');
    summaryPill.classList.add('selection-summary');
    pills.appendChild(summaryPill);
    if (item.single_zone_fallback) {
      pills.lastChild.title = '직속 하위 그룹이 없어 층 그룹 전체를 R1로 출력합니다.';
    }
  }
  content.appendChild(path);
  content.appendChild(pills);

  var checkbox = document.createElement('input');
  checkbox.type = 'checkbox';
  checkbox.checked = item.visible !== false && item.excluded !== true;
  checkbox.disabled = item.excluded === true;
  checkbox.value = item.id;
  checkbox.className = 'node-checkbox';
  checkbox.dataset.kind = kind;
  checkbox.dataset.zoneCount = depth === 0 && kind === 'rm' ? Number(item.zone_count || 0) : 1;
  checkbox.addEventListener('change', function () {
    setTreeChecked(node, checkbox.checked);
    updateAncestorChecks(node);
    updateSelectionCount();
  });

  row.appendChild(expander);
  row.appendChild(content);
  row.appendChild(checkbox);
  node.appendChild(row);

  if (children.length) {
    var childContainer = document.createElement('div');
    childContainer.className = 'tree-children hidden';
    children.forEach(function (child) {
      childContainer.appendChild(treeNodeElement(child, kind, depth + 1));
    });
    node.appendChild(childContainer);

    var toggleExpanded = function () {
      var expanded = node.classList.toggle('expanded');
      childContainer.classList.toggle('hidden', !expanded);
      expander.title = expanded ? '하위 요소 접기' : '하위 요소 펼치기';
    };
    expander.addEventListener('click', toggleExpanded);
    content.addEventListener('dblclick', toggleExpanded);
    syncNodeFromChildren(node);
  }

  return node;
}

function entityTypePill(candidate) {
  var isGroup = candidate.entity_type === 'Group';
  var label;
  if (isGroup) {
    label = candidate.solid ? 'Solid' : 'Group';
  } else {
    label = candidate.solid ? 'SolidComponent' : 'Component';
  }
  return pill(label, candidate.solid ? 'solid' : '');
}

function pill(text, tone) {
  var element = document.createElement('span');
  element.className = 'pill' + (tone ? ' ' + tone : '');
  element.textContent = text;
  return element;
}

function emptyRow(message) {
  var element = document.createElement('div');
  element.className = 'empty';
  element.textContent = message;
  return element;
}

function selectedIds() {
  return Array.prototype.reduce.call(document.querySelectorAll('.tree-node.root-node'), function (ids, node) {
    return ids.concat(selectedFrontierInputs(node).map(function (input) { return input.value; }));
  }, []);
}

function nodeCheckbox(node) {
  return node.firstElementChild.querySelector('.node-checkbox');
}

function childNodes(node) {
  var children = node.children.length > 1 ? node.children[1] : null;
  return children ? Array.prototype.filter.call(children.children, function (child) {
    return child.classList.contains('tree-node');
  }) : [];
}

function selectedFrontierInputs(node) {
  var checkbox = nodeCheckbox(node);
  if (checkbox.disabled) return [];
  if (checkbox.checked && !checkbox.indeterminate) return [checkbox];
  return childNodes(node).reduce(function (inputs, child) {
    return inputs.concat(selectedFrontierInputs(child));
  }, []);
}

function setTreeChecked(node, checked) {
  var input = nodeCheckbox(node);
  if (!input.disabled) {
    input.checked = checked;
    input.indeterminate = false;
  }
  var children = childNodes(node);
  children.forEach(function (child) { setTreeChecked(child, checked); });
  if (children.length) syncNodeFromChildren(node);
}

function updateAncestorChecks(node) {
  var childContainer = node.parentElement;
  var parentNode = childContainer && childContainer.parentElement;
  if (!parentNode || !parentNode.classList.contains('tree-node')) return;

  var states = childNodes(parentNode).map(function (child) { return nodeCheckbox(child); });
  var parentInput = nodeCheckbox(parentNode);
  var allChecked = states.every(function (input) { return input.checked && !input.indeterminate; });
  var allUnchecked = states.every(function (input) { return !input.checked && !input.indeterminate; });
  parentInput.checked = allChecked;
  parentInput.indeterminate = !allChecked && !allUnchecked;
  updateAncestorChecks(parentNode);
}

function syncNodeFromChildren(node) {
  var states = childNodes(node).map(function (child) { return nodeCheckbox(child); });
  if (!states.length) return;

  var input = nodeCheckbox(node);
  var allChecked = states.every(function (childInput) { return childInput.checked && !childInput.indeterminate; });
  var allUnchecked = states.every(function (childInput) { return !childInput.checked && !childInput.indeterminate; });
  input.checked = allChecked;
  input.indeterminate = !allChecked && !allUnchecked;
}

function updateSelectionCount() {
  var count = selectedIds().length;
  var selectedBoundingBoxes = selectedRootCount('bounding_box');
  var selectedStructures = selectedRootCount('structure');
  var rmOutputCount = Array.prototype.reduce.call(document.querySelectorAll('.tree-node.root-node[data-kind="rm"]'), function (total, node) {
    var rootInput = nodeCheckbox(node);
    if (rootInput.checked && !rootInput.indeterminate) {
      return total + Number(rootInput.dataset.zoneCount || 0);
    }
    return total + selectedFrontierInputs(node).length;
  }, 0);
  setText('selection-count', count + '개 후보 선택됨');
  setText('summary-rm-zone', rmOutputCount);
  setText('summary-total', (selectedBoundingBoxes > 0 ? 1 : 0) + selectedStructures + rmOutputCount);
  document.querySelectorAll('.tree-node.root-node').forEach(updateRootSelectionSummary);
  document.getElementById('export-button').disabled = exportPending || count === 0;
}

function selectedRootCount(kind) {
  return Array.prototype.reduce.call(
    document.querySelectorAll('.tree-node.root-node[data-kind="' + kind + '"]'),
    function (total, node) { return total + (selectedFrontierInputs(node).length > 0 ? 1 : 0); },
    0
  );
}

function selectedDirectItemCount(rootNode) {
  var rootInput = nodeCheckbox(rootNode);
  var total = Number(rootNode.dataset.itemCount || 1);
  if (rootInput.checked && !rootInput.indeterminate) return total;

  var children = childNodes(rootNode);
  if (!children.length) return rootInput.checked ? 1 : 0;
  return children.filter(function (child) { return selectedFrontierInputs(child).length > 0; }).length;
}

function updateRootSelectionSummary(rootNode) {
  var summary = rootNode.querySelector('.selection-summary');
  if (!summary) return;

  var total = Number(rootNode.dataset.itemCount || 1);
  var noun = rootNode.dataset.itemNoun;
  var selected = selectedDirectItemCount(rootNode);
  var excluded = excludedDirectItemCount(rootNode);
  summary.textContent = total + '개 ' + noun + ' 중 ' + selected + '개';
  if (excluded > 0) summary.textContent += ' (' + excluded + '개 제외)';
}

function excludedDirectItemCount(rootNode) {
  var children = childNodes(rootNode);
  if (!children.length) return nodeCheckbox(rootNode).disabled ? 1 : 0;
  return children.filter(function (child) { return nodeCheckbox(child).disabled; }).length;
}

function toggleKind(kind) {
  var roots = document.querySelectorAll('.tree-node.root-node[data-kind="' + kind + '"]');
  var allChecked = Array.prototype.every.call(roots, function (node) {
    var inputs = selectableLeafInputs(node);
    return inputs.length === 0 || inputs.every(function (input) { return input.checked; });
  });
  Array.prototype.forEach.call(roots, function (node) { setTreeChecked(node, !allChecked); });
  updateSelectionCount();
}

function selectableLeafInputs(node) {
  var input = nodeCheckbox(node);
  if (input.disabled) return [];

  var children = childNodes(node).filter(function (child) { return !nodeCheckbox(child).disabled; });
  if (!children.length) return [input];
  return children.reduce(function (inputs, child) {
    return inputs.concat(selectableLeafInputs(child));
  }, []);
}

function setExportEnabled(enabled) {
  exportPending = !enabled;
  document.getElementById('refresh-button').disabled = !enabled;
  document.getElementById('settings-button').disabled = !enabled;
  document.getElementById('close-button').disabled = !enabled;
  updateSelectionCount();
}

function exportCancelled(message) {
  setExportEnabled(true);
  if (message) showNotice(message, 'info');
}

function showError(message) {
  setExportEnabled(true);
  showNotice(message, 'error');
}

function showNotice(message, tone) {
  var notice = document.getElementById('notice');
  notice.textContent = message || '';
  notice.className = 'notice' + (tone === 'info' ? ' info' : '');
}

function clearNotice() {
  var notice = document.getElementById('notice');
  notice.textContent = '';
  notice.className = 'notice hidden';
}

function setText(id, value) {
  document.getElementById(id).textContent = value;
}

function normalizeExportOptions(options) {
  var normalized = Object.assign({}, defaultExportOptions, options || {});
  normalized.triangulated_faces = normalized.triangulated_faces === true;
  normalized.doublesided_faces = normalized.doublesided_faces === true;
  normalized.edges = normalized.edges === true;
  normalized.texture_maps = normalized.texture_maps === true;
  normalized.swap_yz = normalized.swap_yz === true;
  return normalized;
}

function populateOptionsForm(options) {
  document.getElementById('option-triangulated-faces').checked = options.triangulated_faces;
  document.getElementById('option-doublesided-faces').checked = options.doublesided_faces;
  document.getElementById('option-edges').checked = options.edges;
  document.getElementById('option-texture-maps').checked = options.texture_maps;
  document.getElementById('option-swap-yz').checked = options.swap_yz;
  document.getElementById('option-units').value = options.units;
}

function normalizeAliasName(value) {
  return String(value || '').trim().toLowerCase().replace(/[\s_-]+/g, '');
}

function normalizeGroupAliases(aliases) {
  var source = aliases || {};
  var result = {};
  Object.keys(defaultGroupAliases).forEach(function (kind) {
    var values = Array.isArray(source[kind]) ? source[kind] : defaultGroupAliases[kind];
    result[kind] = normalizeGroupAliasRules(values);
  });
  return result;
}

function normalizeGroupAliasRules(values) {
  var seen = {};
  return (Array.isArray(values) ? values : []).reduce(function (items, rule) {
    var sourceRule = typeof rule === 'string' ? { value: rule, match_type: 'exact', enabled: true } : (rule || {});
    var displayName = String(sourceRule.value || sourceRule.name || '').trim();
    var matchType = exclusionMatchLabels[sourceRule.match_type] ? sourceRule.match_type : 'exact';
    var normalizedName = normalizeAliasName(displayName);
    var key = matchType + ':' + normalizedName;
    if (!normalizedName || seen[key]) return items;
    seen[key] = true;
    items.push({
      value: displayName,
      match_type: matchType,
      enabled: typeof rule === 'string' || sourceRule.enabled !== false
    });
    return items;
  }, []);
}

function normalizeFloorNames(floorNames) {
  var source = floorNames || {};
  var result = {};
  Object.keys(defaultFloorNames).forEach(function (kind) {
    var fallback = defaultFloorNames[kind];
    var raw = source[kind];
    var values = Array.isArray(raw) ? raw : (raw && Array.isArray(raw.values) ? raw.values : fallback.values);
    var requestedSelection = Array.isArray(raw) ? null : (raw && raw.selected);
    var seen = {};
    var normalizedValues = values.reduce(function (items, value) {
      var displayName = String(value || '').trim();
      var normalizedName = normalizeAliasName(displayName);
      if (!normalizedName || !/\d+/.test(normalizedName) || seen[normalizedName]) return items;
      seen[normalizedName] = true;
      items.push(displayName);
      return items;
    }, []);
    if (!normalizedValues.length) normalizedValues = fallback.values.slice();
    var selected = normalizedValues.find(function (value) {
      return normalizeAliasName(value) === normalizeAliasName(requestedSelection);
    }) || normalizedValues[0];
    result[kind] = { values: normalizedValues, selected: selected };
  });
  return result;
}

function normalizeExcludedElements(elements) {
  var seen = {};
  return (Array.isArray(elements) ? elements : []).reduce(function (items, rule) {
    var source = typeof rule === 'string' ? { value: rule, match_type: 'exact', enabled: true } : (rule || {});
    var displayName = String(source.value || source.name || '').trim();
    var matchType = exclusionMatchLabels[source.match_type] ? source.match_type : 'exact';
    var normalizedName = normalizeAliasName(displayName);
    var key = matchType + ':' + normalizedName;
    if (!normalizedName || seen[key]) return items;
    seen[key] = true;
    items.push({ value: displayName, match_type: matchType, enabled: source.enabled === true });
    return items;
  }, []);
}

function populateAliasesForm(aliases) {
  Object.keys(defaultGroupAliases).forEach(function (kind) {
    renderAliasRules(kind, aliases[kind]);
  });
}

function aliasRow(kind) {
  return document.querySelector('.alias-row[data-alias-kind="' + kind + '"]');
}

function renderAliasRules(kind, rules) {
  var row = aliasRow(kind);
  var list = row.querySelector('.alias-rule-list');
  list.innerHTML = '';
  if (!rules.length) {
    var empty = document.createElement('li');
    empty.className = 'alias-rule-empty';
    empty.textContent = '등록된 그룹명 규칙이 없습니다.';
    list.appendChild(empty);
    return;
  }

  rules.forEach(function (rule) {
    var item = document.createElement('li');
    item.className = 'alias-rule-item';

    var enabled = document.createElement('input');
    enabled.type = 'checkbox';
    enabled.className = 'alias-rule-enabled';
    enabled.checked = rule.enabled === true;
    enabled.title = '이 그룹명 규칙 사용';

    var value = document.createElement('input');
    value.type = 'text';
    value.className = 'alias-rule-value';
    value.maxLength = 80;
    value.value = rule.value;

    var matchType = document.createElement('select');
    matchType.className = 'alias-rule-match-type';
    Object.keys(exclusionMatchLabels).forEach(function (key) {
      var option = document.createElement('option');
      option.value = key;
      option.textContent = exclusionMatchLabels[key];
      matchType.appendChild(option);
    });
    matchType.value = rule.match_type;

    var remove = document.createElement('button');
    remove.type = 'button';
    remove.className = 'alias-rule-remove';
    remove.textContent = '삭제';
    remove.addEventListener('click', function () { item.remove(); });

    item.appendChild(enabled);
    item.appendChild(value);
    item.appendChild(matchType);
    item.appendChild(remove);
    list.appendChild(item);
  });
}

function aliasRulesFromRow(row) {
  return Array.prototype.map.call(row.querySelectorAll('.alias-rule-item'), function (item) {
    return {
      value: item.querySelector('.alias-rule-value').value,
      match_type: item.querySelector('.alias-rule-match-type').value,
      enabled: item.querySelector('.alias-rule-enabled').checked
    };
  });
}

function readGroupAliasesForm() {
  var aliases = {};
  Object.keys(defaultGroupAliases).forEach(function (kind) {
    aliases[kind] = aliasRulesFromRow(aliasRow(kind));
  });
  return normalizeGroupAliases(aliases);
}

function floorNameRow(kind) {
  return document.querySelector('.floor-name-row[data-floor-name-kind="' + kind + '"]');
}

function renderFloorNameSelect(kind, setting, selectedValue) {
  var row = floorNameRow(kind);
  var select = row.querySelector('select');
  var names = setting.values;
  select.innerHTML = '';
  names.forEach(function (name) {
    var option = document.createElement('option');
    option.value = name;
    option.textContent = name;
    select.appendChild(option);
  });
  var selection = selectedValue || setting.selected;
  if (selection && names.indexOf(selection) >= 0) select.value = selection;
  row.querySelector('.floor-name-remove-button').disabled = names.length <= 1;
}

function populateFloorNamesForm(floorNames) {
  Object.keys(defaultFloorNames).forEach(function (kind) {
    renderFloorNameSelect(kind, floorNames[kind]);
  });
}

function readFloorNamesForm() {
  var floorNames = {};
  Object.keys(defaultFloorNames).forEach(function (kind) {
    var select = floorNameRow(kind).querySelector('select');
    floorNames[kind] = {
      values: Array.prototype.map.call(select.options, function (option) { return option.value; }),
      selected: select.value
    };
  });
  return normalizeFloorNames(floorNames);
}

function addFloorName(row) {
  var input = row.querySelector('.floor-name-input');
  var floorName = input.value.trim();
  if (!floorName || !/\d+/.test(floorName)) return;

  var select = row.querySelector('select');
  var names = Array.prototype.map.call(select.options, function (option) { return option.value; });
  var normalizedName = normalizeAliasName(floorName);
  var existing = names.find(function (value) { return normalizeAliasName(value) === normalizedName; });
  if (existing) {
    select.value = existing;
  } else {
    names.push(floorName);
    renderFloorNameSelect(row.dataset.floorNameKind, { values: names, selected: floorName }, floorName);
  }
  input.value = '';
  input.focus();
}

function removeSelectedFloorName(row) {
  var select = row.querySelector('select');
  var names = Array.prototype.map.call(select.options, function (option) { return option.value; });
  if (names.length <= 1) return;

  names = names.filter(function (value) { return value !== select.value; });
  renderFloorNameSelect(row.dataset.floorNameKind, { values: names, selected: names[0] });
}

function populateExcludedElementsForm(elements) {
  var list = document.getElementById('excluded-rule-list');
  list.innerHTML = '';
  if (!elements.length) {
    var empty = document.createElement('div');
    empty.className = 'excluded-rule-empty';
    empty.textContent = '등록된 제외 규칙이 없습니다.';
    list.appendChild(empty);
    return;
  }

  elements.forEach(function (rule) {
    var row = document.createElement('div');
    row.className = 'excluded-rule-row';

    var enabled = document.createElement('input');
    enabled.type = 'checkbox';
    enabled.className = 'excluded-rule-enabled';
    enabled.checked = rule.enabled === true;
    enabled.title = '이 제외 규칙 사용';

    var value = document.createElement('input');
    value.type = 'text';
    value.className = 'excluded-rule-value';
    value.maxLength = 80;
    value.value = rule.value;

    var matchType = document.createElement('select');
    matchType.className = 'excluded-rule-match-type';
    Object.keys(exclusionMatchLabels).forEach(function (key) {
      var option = document.createElement('option');
      option.value = key;
      option.textContent = exclusionMatchLabels[key];
      matchType.appendChild(option);
    });
    matchType.value = rule.match_type;

    var remove = document.createElement('button');
    remove.type = 'button';
    remove.className = 'excluded-rule-remove';
    remove.textContent = '삭제';
    remove.addEventListener('click', function () { row.remove(); });

    row.appendChild(enabled);
    row.appendChild(value);
    row.appendChild(matchType);
    row.appendChild(remove);
    list.appendChild(row);
  });
}

function readExcludedElementsForm() {
  return normalizeExcludedElements(Array.prototype.map.call(
    document.querySelectorAll('.excluded-rule-row'),
    function (row) {
      return {
        value: row.querySelector('.excluded-rule-value').value,
        match_type: row.querySelector('.excluded-rule-match-type').value,
        enabled: row.querySelector('.excluded-rule-enabled').checked
      };
    }
  ));
}

function addExcludedElement() {
  var input = document.getElementById('excluded-element-input');
  var name = input.value.trim();
  if (!name) return;

  var matchType = document.getElementById('excluded-match-type').value;
  var elements = readExcludedElementsForm();
  var normalizedName = normalizeAliasName(name);
  var existing = elements.find(function (rule) {
    return rule.match_type === matchType && normalizeAliasName(rule.value) === normalizedName;
  });
  if (!existing) elements.push({ value: name, match_type: matchType, enabled: true });
  populateExcludedElementsForm(elements);
  input.value = '';
  input.focus();
}

function addAlias(row) {
  var input = row.querySelector('.alias-input');
  var aliasName = input.value.trim();
  if (!aliasName) return;

  var matchType = row.querySelector('.alias-match-type').value;
  var aliases = aliasRulesFromRow(row);
  var normalizedName = normalizeAliasName(aliasName);
  var existing = aliases.find(function (rule) {
    return rule.match_type === matchType && normalizeAliasName(rule.value) === normalizedName;
  });
  if (existing) {
    existing.enabled = true;
  } else {
    aliases.push({ value: aliasName, match_type: matchType, enabled: true });
  }
  renderAliasRules(row.dataset.aliasKind, normalizeGroupAliasRules(aliases));
  input.value = '';
  input.focus();
}

function readOptionsForm() {
  return {
    units: document.getElementById('option-units').value,
    triangulated_faces: document.getElementById('option-triangulated-faces').checked,
    doublesided_faces: document.getElementById('option-doublesided-faces').checked,
    edges: document.getElementById('option-edges').checked,
    texture_maps: document.getElementById('option-texture-maps').checked,
    swap_yz: document.getElementById('option-swap-yz').checked
  };
}

function openOptionsModal() {
  populateOptionsForm(currentExportOptions || defaultExportOptions);
  populateAliasesForm(currentGroupAliases || defaultGroupAliases);
  populateFloorNamesForm(currentFloorNames || defaultFloorNames);
  populateExcludedElementsForm(currentExcludedElements || defaultExcludedElements);
  showSettingsMenu();
  setBackgroundInert(true);
  document.getElementById('options-modal').classList.remove('hidden');
  document.querySelector('.settings-menu-button').focus();
}

function closeOptionsModal() {
  document.getElementById('options-modal').classList.add('hidden');
  activeSettingsPage = null;
  setBackgroundInert(false);
  document.getElementById('settings-button').focus();
}

function setBackgroundInert(inert) {
  document.querySelectorAll('body > .header, body > #notice, body > main, body > .footer').forEach(function (element) {
    element.inert = inert;
    if (inert) element.setAttribute('aria-hidden', 'true');
    else element.removeAttribute('aria-hidden');
  });
  document.body.classList.toggle('modal-open', inert);
}

function showSettingsMenu() {
  activeSettingsPage = null;
  setText('options-title', 'Settings');
  document.getElementById('settings-menu').classList.remove('hidden');
  document.querySelectorAll('.settings-page').forEach(function (page) { page.classList.add('hidden'); });
  document.getElementById('options-back-button').classList.add('hidden');
  document.getElementById('options-reset-button').classList.add('hidden');
  document.getElementById('options-apply-button').classList.add('hidden');
}

function showSettingsPage(pageName) {
  var titles = {
    export: '내보내기 옵션',
    groups: '그룹명 설정',
    exclusions: '제외 요소 설정'
  };
  activeSettingsPage = pageName;
  setText('options-title', titles[pageName] || 'Settings');
  document.getElementById('settings-menu').classList.add('hidden');
  document.querySelectorAll('.settings-page').forEach(function (page) { page.classList.add('hidden'); });
  document.getElementById('settings-page-' + pageName).classList.remove('hidden');
  document.getElementById('options-back-button').classList.remove('hidden');
  document.getElementById('options-reset-button').classList.remove('hidden');
  document.getElementById('options-apply-button').classList.remove('hidden');
}

function resetSettingsForm() {
  if (activeSettingsPage === 'export') {
    populateOptionsForm(defaultExportOptions);
  } else if (activeSettingsPage === 'groups') {
    populateAliasesForm(normalizeGroupAliases(defaultGroupAliases));
    populateFloorNamesForm(normalizeFloorNames(defaultFloorNames));
  } else if (activeSettingsPage === 'exclusions') {
    populateExcludedElementsForm(normalizeExcludedElements(defaultExcludedElements));
  }
}

function applySettings() {
  currentExportOptions = normalizeExportOptions(readOptionsForm());
  currentGroupAliases = readGroupAliasesForm();
  currentFloorNames = readFloorNamesForm();
  currentExcludedElements = readExcludedElementsForm();
  if (typeof sketchup !== 'undefined' && sketchup.updateSettings) {
    sketchup.updateSettings(currentExportOptions, currentGroupAliases, currentFloorNames, currentExcludedElements);
  }
  closeOptionsModal();
}

document.addEventListener('DOMContentLoaded', function () {
  document.querySelectorAll('[data-toggle-kind]').forEach(function (button) {
    button.addEventListener('click', function () { toggleKind(button.dataset.toggleKind); });
  });
  document.getElementById('refresh-button').addEventListener('click', function () {
    setExportEnabled(false);
    sketchup.refreshScan();
  });
  document.getElementById('settings-button').addEventListener('click', openOptionsModal);
  document.getElementById('options-close-button').addEventListener('click', closeOptionsModal);
  document.getElementById('options-cancel-button').addEventListener('click', closeOptionsModal);
  document.getElementById('options-back-button').addEventListener('click', showSettingsMenu);
  document.getElementById('options-reset-button').addEventListener('click', resetSettingsForm);
  document.getElementById('options-apply-button').addEventListener('click', applySettings);
  document.querySelectorAll('[data-settings-page]').forEach(function (button) {
    button.addEventListener('click', function () { showSettingsPage(button.dataset.settingsPage); });
  });
  document.querySelectorAll('.alias-row').forEach(function (row) {
    row.querySelector('.alias-add-button').addEventListener('click', function () { addAlias(row); });
    row.querySelector('.alias-input').addEventListener('keydown', function (event) {
      if (event.key === 'Enter') {
        event.preventDefault();
        addAlias(row);
      }
    });
  });
  document.querySelectorAll('.floor-name-row').forEach(function (row) {
    row.querySelector('.floor-name-add-button').addEventListener('click', function () { addFloorName(row); });
    row.querySelector('.floor-name-remove-button').addEventListener('click', function () { removeSelectedFloorName(row); });
    row.querySelector('.floor-name-input').addEventListener('keydown', function (event) {
      if (event.key === 'Enter') {
        event.preventDefault();
        addFloorName(row);
      }
    });
  });
  document.getElementById('excluded-element-add-button').addEventListener('click', addExcludedElement);
  document.getElementById('excluded-element-input').addEventListener('keydown', function (event) {
    if (event.key === 'Enter') {
      event.preventDefault();
      addExcludedElement();
    }
  });
  document.getElementById('options-modal').addEventListener('click', function (event) {
    if (event.target === event.currentTarget) closeOptionsModal();
  });
  document.getElementById('close-button').addEventListener('click', function () {
    sketchup.closeDialog();
  });
  document.getElementById('export-button').addEventListener('click', function () {
    var ids = selectedIds();
    if (!ids.length) return;
    clearNotice();
    setExportEnabled(false);
    sketchup.startExport(ids, currentExportOptions || defaultExportOptions);
  });
  document.addEventListener('keydown', function (event) {
    if (event.key === 'Escape' && !document.getElementById('options-modal').classList.contains('hidden')) {
      if (activeSettingsPage) showSettingsMenu();
      else closeOptionsModal();
    }
  });
  sketchup.domReady();
});
