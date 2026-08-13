(function () {
  'use strict';

  function block(event) {
    event.preventDefault();
    event.stopPropagation();
  }

  window.addEventListener('dragover', block, true);
  window.addEventListener('drop', block, true);
}());
