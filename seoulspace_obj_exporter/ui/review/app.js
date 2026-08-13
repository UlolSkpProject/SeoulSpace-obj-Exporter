var currentPayload = null;
var exportPending = false;

function renderScan(payload) {
  currentPayload = payload;
  exportPending = false;
  setExportEnabled(true);
  clearNotice();

  var summary = payload.summary || {};
  setText('summary-bb', summary.bounding_box_count || 0);
  setText('summary-structure', summary.structure_count || 0);
  setText('summary-rm-floor', summary.rm_floor_count || 0);
  setText('summary-rm-zone', summary.rm_zone_count || 0);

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
  var label = document.createElement('label');
  label.className = 'candidate';

  var checkbox = document.createElement('input');
  checkbox.type = 'checkbox';
  checkbox.checked = true;
  checkbox.value = candidate.id;
  checkbox.dataset.kind = kind;
  checkbox.addEventListener('change', updateSelectionCount);

  var path = document.createElement('span');
  path.className = 'candidate-path';
  path.textContent = candidate.path;
  path.title = candidate.path;

  var pills = document.createElement('span');
  pills.className = 'pills';
  pills.appendChild(entityTypePill(candidate));
  if (kind === 'rm') {
    pills.appendChild(pill(candidate.zone_count + '개 구역', candidate.single_zone_fallback ? 'warning' : ''));
    if (candidate.single_zone_fallback) {
      pills.lastChild.title = '직속 하위 그룹이 없어 층 그룹 전체를 R1로 출력합니다.';
    }
  }

  label.appendChild(checkbox);
  label.appendChild(path);
  label.appendChild(pills);
  return label;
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
  return Array.prototype.map.call(
    document.querySelectorAll('.candidate input[type="checkbox"]:checked'),
    function (checkbox) { return checkbox.value; }
  );
}

function updateSelectionCount() {
  var count = selectedIds().length;
  setText('selection-count', count + '개 후보 선택됨');
  document.getElementById('export-button').disabled = exportPending || count === 0;
}

function toggleKind(kind) {
  var boxes = document.querySelectorAll('input[data-kind="' + kind + '"]');
  var allChecked = Array.prototype.every.call(boxes, function (box) { return box.checked; });
  Array.prototype.forEach.call(boxes, function (box) { box.checked = !allChecked; });
  updateSelectionCount();
}

function setExportEnabled(enabled) {
  exportPending = !enabled;
  document.getElementById('refresh-button').disabled = !enabled;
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

document.addEventListener('DOMContentLoaded', function () {
  document.querySelectorAll('[data-toggle-kind]').forEach(function (button) {
    button.addEventListener('click', function () { toggleKind(button.dataset.toggleKind); });
  });
  document.getElementById('refresh-button').addEventListener('click', function () {
    setExportEnabled(false);
    sketchup.refreshScan();
  });
  document.getElementById('close-button').addEventListener('click', function () {
    sketchup.closeDialog();
  });
  document.getElementById('export-button').addEventListener('click', function () {
    var ids = selectedIds();
    if (!ids.length) return;
    clearNotice();
    setExportEnabled(false);
    sketchup.startExport(ids);
  });
  sketchup.domReady();
});
