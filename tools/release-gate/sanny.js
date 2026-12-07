(() => {
  const rows = [...document.querySelectorAll('tr')].map(tr => {
    const tds = [...tr.querySelectorAll('td')];
    if (!tds.length) return null;
    const label = tds[0].innerText.trim().replace(/\s+/g, ' ');
    const res = tds[1] ? tds[1].innerText.trim().replace(/\s+/g, ' ') : '';
    const cls = (tds[1] ? tds[1].className : '') + '|' + tr.className;
    return label + ' = ' + res + ' [' + cls + ']';
  }).filter(Boolean);
  const bad = [...document.querySelectorAll('td.fail, td.undefined, td.missing, td.absent')].map(e => (e.parentElement.children[0] ? e.parentElement.children[0].innerText.trim().slice(0, 50) : '?') + ':' + e.className);
  const classes = {};
  for (const td of document.querySelectorAll('td')) { const c = td.className; if (c) classes[c] = (classes[c] || 0) + 1; }
  return JSON.stringify({ rows, bad, classes, title: document.title }, null, 1);
})()
