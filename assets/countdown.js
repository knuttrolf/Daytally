// Live countdown. Uses the visitor's local time, and picks the next date
// from a list, so it stays correct even if the site hasn't been rebuilt.
(function () {
  var el = document.querySelector('.countdown');
  if (!el) return;
  var dates = el.getAttribute('data-dates').split(',');
  var name = el.getAttribute('data-name');

  function parse(s) { var p = s.split('-'); return new Date(+p[0], +p[1] - 1, +p[2]); }
  function set(cls, v) { var b = el.querySelector(cls); if (b) b.textContent = v; }

  function tick() {
    var now = new Date();
    var today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    var target = null;
    for (var i = 0; i < dates.length; i++) {
      var d = parse(dates[i]);
      if (d >= today) { target = d; break; }
    }
    if (!target) return;

    if (target.getTime() === today.getTime()) {
      el.innerHTML = '';
      var p = document.createElement('p');
      p.className = 'today';
      p.textContent = "It's " + name + ' today!';
      el.appendChild(p);
      return;
    }

    var s = Math.max(0, Math.floor((target - now) / 1000));
    set('.cd-d', Math.floor(s / 86400));
    set('.cd-h', Math.floor((s % 86400) / 3600));
    set('.cd-m', Math.floor((s % 3600) / 60));
    set('.cd-s', s % 60);

    var calDays = Math.round((Date.UTC(target.getFullYear(), target.getMonth(), target.getDate()) -
                              Date.UTC(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000);
    var spans = document.querySelectorAll('.js-days');
    for (var j = 0; j < spans.length; j++) spans[j].textContent = calDays;
  }

  tick();
  setInterval(tick, 1000);
})();
