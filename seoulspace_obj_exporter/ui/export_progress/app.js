var icons = {
  pending: '\u25CB',
  running: '\u25CF',
  complete: '\u2713',
  failed: '\u00D7'
};

var progressPayload = null;
var terminalResultShown = false;
var running = false;

function init(payload) {
  progressPayload = payload || { stages: [], jobs: [] };
  terminalResultShown = false;
  running = false;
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
}

function setJobRunning(payload) {
  setCellStatus(payload.index, 'running');
  setText('detail-phase', 'OBJ 내보내는 중');
  setText('detail-count', payload.index + ' / ' + payload.total);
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

document.addEventListener('dragstart', function (event) {
  if (!event.target.closest('.result-title, .result-message')) event.preventDefault();
});
