// Date calculators. Everything runs in the browser; nothing is sent anywhere.
(function () {
  function parse(v) { if (!v) return null; var p = v.split('-'); return new Date(+p[0], +p[1] - 1, +p[2]); }
  function iso(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function fmt(d) { return d.toLocaleDateString(undefined, { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric' }); }
  function num(n) { return n.toLocaleString(); }
  function pl(n, w) { return num(n) + ' ' + w + (n === 1 ? '' : 's'); }
  function dayDiff(a, b) {
    return Math.round((Date.UTC(b.getFullYear(), b.getMonth(), b.getDate()) -
                       Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) / 86400000);
  }
  function ymd(a, b) { // assumes a <= b
    var y = b.getFullYear() - a.getFullYear(), m = b.getMonth() - a.getMonth(), d = b.getDate() - a.getDate();
    if (d < 0) { m--; d += new Date(b.getFullYear(), b.getMonth(), 0).getDate(); }
    if (m < 0) { y--; m += 12; }
    return [y, m, d];
  }
  function addMonths(d, n) {
    var y = d.getFullYear(), m = d.getMonth() + n;
    var last = new Date(y, m + 1, 0).getDate();
    return new Date(y, m, Math.min(d.getDate(), last));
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
      var p = ymd(lo, hi);
      return '<p class="big">' + pl(days, 'day') + '</p>' +
        '<p>' + pl(Math.floor(days / 7), 'week') + ' and ' + pl(days % 7, 'day') + '</p>' +
        '<p>' + pl(p[0], 'year') + ', ' + pl(p[1], 'month') + ', ' + pl(p[2], 'day') + '</p>' +
        (sign < 0 ? '<p>(The end date is before the start date.)</p>' : '');
    },
    age: function (f) {
      var dob = parse(val(f, 'dob')), on = parse(val(f, 'on'));
      if (!dob || !on) return '';
      if (dob > on) return '<p>The date of birth is after the second date.</p>';
      var p = ymd(dob, on), days = dayDiff(dob, on);
      var next = new Date(on.getFullYear(), dob.getMonth(), dob.getDate());
      if (next < on) next = new Date(on.getFullYear() + 1, dob.getMonth(), dob.getDate());
      var toBday = dayDiff(on, next);
      return '<p class="big">' + pl(p[0], 'year') + '</p>' +
        '<p>' + pl(p[0], 'year') + ', ' + pl(p[1], 'month') + ' and ' + pl(p[2], 'day') + '</p>' +
        '<p>That is ' + pl(days, 'day') + ' or ' + pl(Math.floor(days / 7), 'week') + '.</p>' +
        '<p>' + (toBday === 0 ? 'Happy birthday!' : 'Next birthday in ' + pl(toBday, 'day') + ' (' + fmt(next) + ').') + '</p>';
    },
    add: function (f) {
      var a = parse(val(f, 'a')), n = parseInt(val(f, 'n'), 10), op = +val(f, 'op'), unit = val(f, 'unit');
      if (!a || isNaN(n)) return '';
      n = n * op;
      var r = unit === 'd' ? new Date(a.getFullYear(), a.getMonth(), a.getDate() + n)
            : unit === 'w' ? new Date(a.getFullYear(), a.getMonth(), a.getDate() + n * 7)
            : unit === 'm' ? addMonths(a, n) : addMonths(a, n * 12);
      return '<p class="big">' + fmt(r) + '</p><p>' + pl(Math.abs(dayDiff(a, r)), 'day') + (n < 0 ? ' before ' : ' after ') + fmt(a) + '.</p>';
    },
    business: function (f) {
      var a = parse(val(f, 'a')), b = parse(val(f, 'b'));
      if (!a || !b) return '';
      if (b < a) { var t = a; a = b; b = t; }
      var total = dayDiff(a, b) + 1, full = Math.floor(total / 7), work = full * 5;
      for (var i = full * 7; i < total; i++) {
        var w = new Date(a.getFullYear(), a.getMonth(), a.getDate() + i).getDay();
        if (w !== 0 && w !== 6) work++;
      }
      return '<p class="big">' + pl(work, 'business day') + '</p><p>' + pl(total - work, 'weekend day') +
        ' excluded, out of ' + pl(total, 'calendar day') + ' (start and end dates included).</p>';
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
