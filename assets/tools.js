// Date calculators. Everything runs in the browser; nothing is sent anywhere.
// Text comes from window.DT, which the page sets from lang/*.json.
(function () {
  var T = window.DT;
  var LOC = T.locale;

  function parse(v) { if (!v) return null; var p = v.split('-'); return new Date(+p[0], +p[1] - 1, +p[2]); }
  function iso(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function fmt(d) { return d.toLocaleDateString(LOC, { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric' }); }
  function num(n) { return n.toLocaleString(LOC); }
  function pl(n, w) { return num(n) + ' ' + (n === 1 ? w[0] : w[1]); }
  function t(s, v) { for (var k in v) s = s.split('{' + k + '}').join(v[k]); return s; }
  function dayDiff(a, b) {
    return Math.round((Date.UTC(b.getFullYear(), b.getMonth(), b.getDate()) -
                       Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) / 86400000);
  }
  function ymd(a, b) { // assumes a <= b
    var y = b.getFullYear() - a.getFullYear(), m = b.getMonth() - a.getMonth(), d = b.getDate() - a.getDate();
    if (d < 0) { m--; d += new Date(b.getFullYear(), b.getMonth(), 0).getDate(); }
    if (m < 0) { y--; m += 12; }
    return { y: pl(y, T.year), m: pl(m, T.month), d: pl(d, T.day) };
  }
  function addMonths(d, n) {
    var y = d.getFullYear(), m = d.getMonth() + n;
    var last = new Date(y, m + 1, 0).getDate();
    return new Date(y, m, Math.min(d.getDate(), last));
  }
  function easter(y) {
    var a = y % 19, b = Math.floor(y / 100), c = y % 100, d = Math.floor(b / 4), e = b % 4,
        f = Math.floor((b + 8) / 25), g = Math.floor((b - f + 1) / 3), h = (19 * a + b - d - g + 15) % 30,
        i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451),
        mo = Math.floor((h + l - 7 * m + 114) / 31), da = ((h + l - 7 * m + 114) % 31) + 1;
    return new Date(y, mo - 1, da);
  }
  // Norwegian public holidays (helligdager / roede dager) for one year
  function holidaySet(y) {
    var s = {};
    if (T.holidays !== 'no') return s;
    var e = easter(y);
    [[0, 1], [4, 1], [4, 17], [11, 25], [11, 26]].forEach(function (md) { s[iso(new Date(y, md[0], md[1]))] = 1; });
    // skjaertorsdag, langfredag, 1. og 2. paaskedag, Kristi himmelfart, 1. og 2. pinsedag
    [-3, -2, 0, 1, 39, 49, 50].forEach(function (o) { s[iso(new Date(y, e.getMonth(), e.getDate() + o))] = 1; });
    return s;
  }
  function val(f, name) { return f.elements[name].value; }

  var tools = {
    between: function (f) {
      var a = parse(val(f, 'a')), b = parse(val(f, 'b'));
      if (!a || !b) return '';
      var days = dayDiff(a, b), sign = days < 0 ? -1 : 1;
      days = Math.abs(days) + (f.elements.inc.checked ? 1 : 0);
      var lo = sign > 0 ? a : b, hi = sign > 0 ? b : a;
      if (f.elements.inc.checked) hi = new Date(hi.getFullYear(), hi.getMonth(), hi.getDate() + 1);
      return '<p class="big">' + pl(days, T.day) + '</p>' +
        '<p>' + t(T.weeksDays, { w: pl(Math.floor(days / 7), T.week), d: pl(days % 7, T.day) }) + '</p>' +
        '<p>' + t(T.ymd, ymd(lo, hi)) + '</p>' +
        (sign < 0 ? '<p>' + T.endBefore + '</p>' : '');
    },
    age: function (f) {
      var dob = parse(val(f, 'dob')), on = parse(val(f, 'on'));
      if (!dob || !on) return '';
      if (dob > on) return '<p>' + T.dobAfter + '</p>';
      var p = ymd(dob, on), days = dayDiff(dob, on);
      var next = new Date(on.getFullYear(), dob.getMonth(), dob.getDate());
      if (next < on) next = new Date(on.getFullYear() + 1, dob.getMonth(), dob.getDate());
      var toBday = dayDiff(on, next);
      return '<p class="big">' + p.y + '</p>' +
        '<p>' + t(T.ymdAnd, p) + '</p>' +
        '<p>' + t(T.ageTotal, { days: pl(days, T.day), weeks: pl(Math.floor(days / 7), T.week) }) + '</p>' +
        '<p>' + (toBday === 0 ? T.happy : t(T.nextBday, { n: pl(toBday, T.day), date: fmt(next) })) + '</p>';
    },
    add: function (f) {
      var a = parse(val(f, 'a')), n = parseInt(val(f, 'n'), 10), op = +val(f, 'op'), unit = val(f, 'unit');
      if (!a || isNaN(n)) return '';
      n = n * op;
      var r = unit === 'd' ? new Date(a.getFullYear(), a.getMonth(), a.getDate() + n)
            : unit === 'w' ? new Date(a.getFullYear(), a.getMonth(), a.getDate() + n * 7)
            : unit === 'm' ? addMonths(a, n) : addMonths(a, n * 12);
      return '<p class="big">' + fmt(r) + '</p><p>' +
        t(T.addResult, { n: pl(Math.abs(dayDiff(a, r)), T.day), dir: n < 0 ? T.before : T.after, date: fmt(a) }) + '</p>';
    },
    business: function (f) {
      var a = parse(val(f, 'a')), b = parse(val(f, 'b'));
      if (!a || !b) return '';
      if (b < a) { var tmp = a; a = b; b = tmp; }
      var total = dayDiff(a, b) + 1, work = 0, hol = 0, cache = {};
      for (var i = 0; i < total && i < 40000; i++) {
        var d = new Date(a.getFullYear(), a.getMonth(), a.getDate() + i), w = d.getDay();
        if (w === 0 || w === 6) continue;
        var y = d.getFullYear();
        if (!cache[y]) cache[y] = holidaySet(y);
        if (cache[y][iso(d)]) { hol++; continue; }
        work++;
      }
      return '<p class="big">' + pl(work, T.bizDay) + '</p><p>' +
        t(T.bizNote, { off: pl(total - work, T.offDay), hol: pl(hol, T.holiday), total: pl(total, T.calDay) }) + '</p>';
    }
  };

  var forms = document.querySelectorAll('form[data-tool]');
  for (var i = 0; i < forms.length; i++) (function (f) {
    var out = f.parentNode.querySelector('.result');
    var todayInputs = f.querySelectorAll('input[data-today]');
    for (var j = 0; j < todayInputs.length; j++) if (!todayInputs[j].value) todayInputs[j].value = iso(new Date());
    var b = f.elements.b;
    if (b && !b.value) { var d = new Date(); b.value = iso(new Date(d.getFullYear(), d.getMonth(), d.getDate() + 30)); }
    function run(e) { if (e && e.type === 'submit') e.preventDefault(); out.innerHTML = tools[f.getAttribute('data-tool')](f) || ''; }
    f.addEventListener('submit', run);
    f.addEventListener('input', run);
    f.addEventListener('change', run);
    run();
  })(forms[i]);
})();
