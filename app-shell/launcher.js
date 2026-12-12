// SignSpeak app launcher: remembers which SignSpeak server to open.
(function () {
  var KEY = "signspeak.server";
  var params = new URLSearchParams(location.search);
  var failed = document.body.dataset.page === "offline";
  var changing = params.has("change");

  var form = document.getElementById("server-form");
  var input = document.getElementById("server");
  var status = document.getElementById("status");
  var statusText = document.getElementById("status-text");
  var cancel = document.getElementById("cancel");
  var error = document.getElementById("form-error");

  function normalize(raw) {
    var value = (raw || "").trim();
    if (!value) return "";
    if (!/^https?:\/\//i.test(value)) {
      var local = /^(localhost|127\.|\[::1\])/i.test(value);
      value = (local ? "http://" : "https://") + value;
    }
    try {
      var url = new URL(value);
      return url.origin;
    } catch {
      return "";
    }
  }

  function open(origin) {
    location.replace(origin + "/demo");
  }

  var saved = normalize(localStorage.getItem(KEY));
  if (saved) input.value = saved;

  var timer = 0;
  if (saved && !failed && !changing) {
    status.hidden = false;
    statusText.textContent = "Opening " + saved.replace(/^https?:\/\//, "") + "…";
    timer = setTimeout(function () { open(saved); }, 700);
    cancel.hidden = false;
  }

  cancel.addEventListener("click", function () {
    clearTimeout(timer);
    status.hidden = true;
    cancel.hidden = true;
    input.focus();
  });

  form.addEventListener("submit", function (event) {
    event.preventDefault();
    clearTimeout(timer);
    var origin = normalize(input.value);
    if (!origin) {
      error.hidden = false;
      input.focus();
      return;
    }
    error.hidden = true;
    localStorage.setItem(KEY, origin);
    open(origin);
  });

  if (failed) {
    var where = document.getElementById("failed-server");
    if (where) where.textContent = saved ? saved.replace(/^https?:\/\//, "") : "the server";
  }
})();
