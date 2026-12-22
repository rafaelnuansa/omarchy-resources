// Ambil frame terakhir `top -bn2` lalu saring & urutkan
function parse(out) {
  var frames = out.split(/\n\s*PID\s+USER[^\n]*\n/)
  return frames[frames.length - 1].split("\n").map(function(line) {
    var f = line.trim().split(/\s+/)
    if (f.length < 12 || !/^\d+$/.test(f[0])) return null
    return { pid: Number(f[0]), cpu: Number(f[8]), mem: Number(f[9]), name: f.slice(11).join(" ") }
  }).filter(function(p) { return p && p.name !== "top" })
}
function view(list, query, key, limit) {
  var q = query.trim().toLowerCase()
  return list.filter(function(p) { return !q || p.name.toLowerCase().indexOf(q) >= 0 || String(p.pid) === q })
    .sort(function(a, b) { return b[key] - a[key] }).slice(0, limit)
}
