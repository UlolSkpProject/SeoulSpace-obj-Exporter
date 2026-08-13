var icons = {
  pending: '\u25CB',
  running: '\u25CF',
  complete: '\u2713',
  failed: '\u00D7',
  cancelled: '\u2013'
};

var progressPayload = null;
var terminalResultShown = false;
var running = false;

function init(payload) {
  progressPayload = payload || { stages: [], jobs: [] };
  terminalResultShown = false;
  running = false;
  document.getElementById('running-actions').classList.add('hidden');
  document.getElementById('cancel-button').disabled = false;
  document.getElementById('cancel-button').textContent = 'Cancel';
  renderStages(progressPayload.stages || []);
  renderProgressCells(progressPayload.jobs || []);
  setText('detail-count', '0 / ' + (progressPayload.jobs || []).length);
  setText('detail-current', progressPayload.directory || '');
}

function renderStages(stages) {
  var list = document.getElementById('steps');
  list.innerHTML = '';
  stages.forEach(function (stage) {
    var row = document.createElement('li');
    row.id = 'step-' + stage.key;
    row.className = 'pending';

    var icon = document.createElement('span');
    icon.className = 'icon';
    icon.textContent = icons.pending;

    var content = document.createElement('span');
    content.className = 'step-content';

    var label = document.createElement('span');
    label.textContent = stage.label;
    var count = document.createElement('span');
    count.className = 'step-count';
    count.textContent = stage.count + '개 파일';

    content.appendChild(label);
    content.appendChild(count);
    row.appendChild(icon);
    row.appendChild(content);
    list.appendChild(row);
  });
}

function renderProgressCells(jobs) {
  var container = document.getElementById('progress-cells');
  container.innerHTML = '';
  jobs.forEach(function (job, index) {
    var cell = document.createElement('span');
    cell.id = 'progress-cell-' + index;
    cell.className = 'progress-cell';
    cell.title = job.filename;
    container.appendChild(cell);
  });
}

function setStatus(step, status) {
  var row = document.getElementById('step-' + step);
  if (!row) return;
  row.className = status;
  row.querySelector('.icon').textContent = icons[status] || icons.pending;
}

function setRunning(value) {
  running = value === true;
  document.getElementById('running-actions').classList.toggle('hidden', !running);
}

function setCancelRequested() {
  var button = document.getElementById('cancel-button');
  button.disabled = true;
  button.textContent = '취소 요청됨';
  setText('detail-phase', '취소 대기 중');
  setText('detail-message', '현재 SketchUp Export 호출이 끝나면 남은 작업을 취소합니다.');
}

function setJobRunning(payload) {
  setCellStatus(payload.index, 'running');
  setText('detail-phase', '내보내기 준비 중');
  setText('detail-count', payload.index + ' / ' + payload.total);
  setText('detail-message', payload.filename + ' 대상의 가시성을 준비하고 있습니다.');
  setText('detail-current', payload.filename);
}

function setJobExporting(payload) {
  setText('detail-phase', 'OBJ 내보내는 중');
  setText('detail-message', payload.filename + ' 파일을 생성하고 있습니다.');
  setText('detail-current', payload.filename);
}

function setJobComplete(payload) {
  setCellStatus(payload.index, 'complete');
  setText('detail-count', payload.completed + ' / ' + payload.total);
  setText('detail-message', payload.filename + ' 완료');
  setText('detail-current', payload.filename);
}

function setJobFailed(payload) {
  setCellStatus(payload.index, 'failed');
  setText('detail-count', payload.completed + ' / ' + payload.total);
  setText('detail-message', payload.filename + ' 실패');
  setText('detail-current', payload.error || payload.filename);
}

function setJobCancelled(payload) {
  setCellStatus(payload.index, 'cancelled');
  setText('detail-message', payload.filename + ' 취소됨');
  setText('detail-current', payload.filename);
}

function setCellStatus(index, status) {
  var cell = document.getElementById('progress-cell-' + index);
  if (cell) cell.className = 'progress-cell ' + status;
}

var actionConfig = {
  close: { label: '확인', callback: 'closeDialog' },
  openFolder: { label: '폴더 열기', callback: 'openFolder' }
};

function setResult(payload) {
  terminalResultShown = true;
  var result = document.getElementById('result');
  result.className = 'result ' + (payload.status || 'neutral');
  setText('result-title', payload.title || '');
  setText('result-message', payload.message || '');

  var actions = document.getElementById('result-actions');
  actions.innerHTML = '';
  (payload.actions || []).forEach(function (actionName) {
    var config = actionConfig[actionName];
    if (!config) return;
    var button = document.createElement('button');
    button.type = 'button';
    button.textContent = config.label;
    button.addEventListener('click', function () {
      if (typeof sketchup !== 'undefined' && sketchup[config.callback]) {
        sketchup[config.callback]();
      }
    });
    actions.appendChild(button);
  });
}

function setText(id, value) {
  var element = document.getElementById(id);
  if (element) element.textContent = value;
}

window.addEventListener('load', function () {
  sketchup.domReady();
  window.requestAnimationFrame(function () {
    window.requestAnimationFrame(function () {
      if (sketchup.visualReady) sketchup.visualReady();
    });
  });
});

document.getElementById('cancel-button').addEventListener('click', function () {
  if (!running) return;
  setCancelRequested();
  if (typeof sketchup !== 'undefined' && sketchup.cancelExport) sketchup.cancelExport();
});

document.addEventListener('dragstart', function (event) {
  if (!event.target.closest('.result-title, .result-message')) event.preventDefault();
});
