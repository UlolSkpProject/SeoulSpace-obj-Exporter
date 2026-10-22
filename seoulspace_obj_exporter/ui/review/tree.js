(function (global) {
  'use strict';

  var app = global.ObjHelper;

  function nodeCheckbox(node) {
    return node.firstElementChild.querySelector('.node-checkbox');
  }

  function childNodes(node) {
    var children = node.children.length > 1 ? node.children[1] : null;
    return children ? Array.prototype.filter.call(children.children, function (child) {
      return child.classList.contains('tree-node');
    }) : [];
  }

  function syncNodeFromChildren(node) {
    var states = childNodes(node).map(function (child) { return nodeCheckbox(child); });
    if (!states.length) return;
    var input = nodeCheckbox(node);
    var allChecked = states.every(function (child) { return child.checked && !child.indeterminate; });
    var allUnchecked = states.every(function (child) { return !child.checked && !child.indeterminate; });
    input.checked = allChecked;
    input.indeterminate = !allChecked && !allUnchecked;
  }

  function updateAncestors(node) {
    var container = node.parentElement;
    var parent = container && container.parentElement;
    if (!parent || !parent.classList.contains('tree-node')) return;
    syncNodeFromChildren(parent);
    updateAncestors(parent);
  }

  function setTreeChecked(node, checked) {
    var input = nodeCheckbox(node);
    if (!input.disabled) {
      input.checked = checked;
      input.indeterminate = false;
    }
    childNodes(node).forEach(function (child) { setTreeChecked(child, checked); });
    syncNodeFromChildren(node);
  }

  function pill(text, tone) {
    var element = document.createElement('span');
    element.className = 'pill' + (tone ? ' ' + tone : '');
    element.textContent = text;
    return element;
  }

  function entityPill(item) {
    var group = item.entity_type === 'Group';
    var label = group ? (item.solid ? '솔리드 그룹' : '그룹') : (item.solid ? '솔리드 컴포넌트' : '컴포넌트');
    return pill(label, item.solid ? 'solid' : '');
  }

  function excludedDirectCount(item) {
    return (item.children || []).filter(function (child) { return child.excluded === true; }).length;
  }

  function treeNodeElement(item, kind, depth) {
    var children = item.children || [];
    var node = document.createElement('div');
    node.className = 'tree-node' + (depth === 0 ? ' root-node' : '');
    node.dataset.depth = depth;
    node.dataset.kind = kind;
    node.dataset.nodeId = item.id;
    if (depth === 0) {
      node.dataset.itemCount = item.item_count === 0 ? 0 : (item.item_count || 1);
      node.dataset.itemNoun = kind === 'rm' ? '구역' : (kind === 'structure' ? '구조' : '요소');
      node.dataset.excludedCount = excludedDirectCount(item);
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
    pills.appendChild(entityPill(item));
    if (item.excluded) pills.appendChild(pill('제외', 'warning'));
    if (depth === 0 && (kind === 'rm' || kind === 'structure')) {
      var total = Number(item.item_count === 0 ? 0 : (item.item_count || 1));
      var summary = pill(total + '개 ' + node.dataset.itemNoun + ' 중 0개', item.single_zone_fallback ? 'warning' : '');
      summary.classList.add('selection-summary');
      pills.appendChild(summary);
    }
    content.appendChild(path);
    content.appendChild(pills);

    var checkbox = document.createElement('input');
    var autoSelectBoundingRoot = kind === 'bounding_box' && depth === 0 && item.excluded !== true;
    checkbox.type = 'checkbox';
    checkbox.checked = autoSelectBoundingRoot || (item.visible !== false && item.excluded !== true);
    checkbox.disabled = item.excluded === true;
    checkbox.value = item.id;
    checkbox.className = 'node-checkbox';
    checkbox.addEventListener('change', function () {
      setTreeChecked(node, checkbox.checked);
      updateAncestors(node);
      app.scheduleSelectionResolution();
    });
    row.appendChild(expander);
    row.appendChild(content);
    row.appendChild(checkbox);
    node.appendChild(row);

    if (children.length) {
      var childContainer = document.createElement('div');
      childContainer.className = 'tree-children hidden';
      children.forEach(function (child) { childContainer.appendChild(treeNodeElement(child, kind, depth + 1)); });
      node.appendChild(childContainer);
      var toggle = function () {
        var expanded = node.classList.toggle('expanded');
        childContainer.classList.toggle('hidden', !expanded);
        expander.title = expanded ? '하위 요소 접기' : '하위 요소 펼치기';
      };
      expander.addEventListener('click', toggle);
      content.addEventListener('dblclick', toggle);
      syncNodeFromChildren(node);
    }
    if (autoSelectBoundingRoot) {
      checkbox.checked = true;
      checkbox.indeterminate = false;
    }
    return node;
  }

  function emptyRow(message, actionLabel, action) {
    var row = document.createElement('div');
    row.className = 'empty';

    var text = document.createElement('span');
    text.textContent = message;
    row.appendChild(text);

    if (actionLabel && action) {
      var button = document.createElement('button');
      button.type = 'button';
      button.className = 'empty-action-button';
      button.textContent = actionLabel;
      button.addEventListener('click', action);
      row.appendChild(button);
    }

    return row;
  }

  function sectionGroups(candidates) {
    var sections = [];
    var bySection = {};
    candidates.forEach(function (candidate) {
      var key = candidate.floor.kind;
      if (!bySection[key]) {
        bySection[key] = { label: candidate.floor.section_label, floors: [], floorByKey: {} };
        sections.push(bySection[key]);
      }
      var section = bySection[key];
      var floorKey = candidate.floor.key;
      if (!section.floorByKey[floorKey]) {
        section.floorByKey[floorKey] = { floor: candidate.floor, items: [] };
        section.floors.push(section.floorByKey[floorKey]);
      }
      section.floorByKey[floorKey].items.push(candidate);
    });
    return sections;
  }

  function renderRootTargets(rootGroups) {
    var normalized = rootGroups || { options: [], selected: {} };
    var options = normalized.options || [];
    var selected = normalized.selected || {};
    var namesById = {};

    options.forEach(function (item) {
      namesById[String(item.id)] = item.name;
    });

    app.state.rootGroups = app.clone({
      options: options,
      selected: selected
    });

    document.querySelectorAll('[data-root-picker-role]').forEach(function (button) {
      var role = button.dataset.rootPickerRole;
      var id = selected[role];
      var name = id && namesById[String(id)] ? namesById[String(id)] : null;
      button.textContent = name || '최상위 Group 선택';
      button.title = name || '최상위 Group 선택';
      button.classList.toggle('unselected', !name);
      button.classList.toggle('selected', !!name);
    });
  }

  function renderCandidates(containerId, candidates, kind) {
    var container = document.getElementById(containerId);
    container.innerHTML = '';
    if (!candidates.length) {
      var role = kind === 'structure' ? 'modeling' : kind;
      var selectedRoots = app.state.rootGroups && app.state.rootGroups.selected || {};
      var rootMissing = !selectedRoots[role];
      var message = rootMissing
        ? '최상위 Group을 선택하세요.'
        : (kind === 'bounding_box' ? 'Bounding Box Group을 확인하세요.' : '설정한 형식과 일치하는 층 Group을 찾지 못했습니다.');
      var canOpenFloorSettings = !rootMissing && (kind === 'structure' || kind === 'rm');
      container.appendChild(emptyRow(
        message,
        canOpenFloorSettings ? '층 설정' : null,
        canOpenFloorSettings ? function () {
          if (app.openSettingsPage) app.openSettingsPage('floors');
        } : null
      ));
      return;
    }
    if (kind === 'bounding_box') {
      candidates.forEach(function (candidate) { container.appendChild(treeNodeElement(candidate, kind, 0)); });
      return;
    }
    sectionGroups(candidates).forEach(function (group) {
      var sectionRow = document.createElement('div');
      sectionRow.className = 'floor-section-group';
      var section = document.createElement('div');
      section.className = 'floor-section-label';
      section.textContent = group.label;
      var floors = document.createElement('div');
      floors.className = 'floor-section-floors';
      group.floors.forEach(function (floorGroup) {
        var floorRow = document.createElement('div');
        floorRow.className = 'floor-entry';
        var floor = document.createElement('div');
        floor.className = 'floor-number';
        if (floorGroup.floor.kind === 'roof') {
          floor.classList.add('roof-floor-number');
          var roofTitle = document.createElement('span');
          roofTitle.textContent = '옥상층';
          var roofNumber = document.createElement('span');
          roofNumber.className = 'roof-floor-subtitle';
          roofNumber.textContent = '(' + floorGroup.floor.number + '층)';
          floor.appendChild(roofTitle);
          floor.appendChild(roofNumber);
        } else {
          floor.textContent = floorGroup.floor.floor_label;
        }
        var list = document.createElement('div');
        list.className = 'candidate-list';
        floorGroup.items.forEach(function (candidate) { list.appendChild(treeNodeElement(candidate, kind, 0)); });
        floorRow.appendChild(floor);
        floorRow.appendChild(list);
        floors.appendChild(floorRow);
      });
      sectionRow.appendChild(section);
      sectionRow.appendChild(floors);
      container.appendChild(sectionRow);
    });
  }

  app.toggleKind = function (kind) {
    var roots = document.querySelectorAll('.tree-node.root-node[data-kind="' + kind + '"]');
    var selectable = [];
    Array.prototype.forEach.call(roots, function (root) {
      selectable = selectable.concat(Array.prototype.filter.call(root.querySelectorAll('.node-checkbox'), function (input) {
        return !input.disabled;
      }));
    });
    var allChecked = selectable.length && selectable.every(function (input) { return input.checked; });
    Array.prototype.forEach.call(roots, function (root) { setTreeChecked(root, !allChecked); });
    app.scheduleSelectionResolution();
  };

  global.renderReview = function (payload) {
    var state = app.state;
    state.payload = payload;
    state.scanToken = payload.scan_token;
    state.selectionRevision = 0;
    state.selectionEnabled = false;
    state.exportPending = false;
    state.currentExportOptions = app.clone(payload.export_options || {});
    state.currentFloorNames = app.clone(payload.floor_names || {});
    state.currentExcludedElements = app.clone(payload.excluded_elements || []);
    state.defaultExportOptions = app.clone(payload.default_export_options || {});
    state.defaultFloorNames = app.clone(payload.default_floor_names || {});
    state.defaultExcludedElements = app.clone(payload.default_excluded_elements || []);
    state.matchTypes = app.clone(payload.name_rule_match_types || []);
    app.clearNotice();
    renderRootTargets(payload.root_groups || {});
    if (payload.warning) app.showNotice(payload.warning, 'info');

    var summary = payload.summary || {};
    app.setText('summary-rm-floor', summary.rm_floor_count || 0);
    (payload.sections || [
      { key: 'bounding_box', container_id: 'bounding-box-list', payload_key: 'bounding_boxes' },
      { key: 'structure', container_id: 'structure-list', payload_key: 'structures' },
      { key: 'rm', container_id: 'rm-list', payload_key: 'rm_floors' }
    ]).forEach(function (section) {
      renderCandidates(section.container_id, payload[section.payload_key] || [], section.key);
    });
    if (app.populateSettings) app.populateSettings();
    app.scheduleSelectionResolution();
  };
}(window));
