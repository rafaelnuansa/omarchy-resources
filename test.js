// node test.js
const assert = require("assert"), fs = require("fs")
const { parse, view } = new Function(fs.readFileSync(__dirname + "/Procs.js", "utf8") + ";return {parse,view}")()
const head = "  PID USER PR NI VIRT RES SHR S %CPU %MEM TIME+ COMMAND\n"
const out = "x\n" + head + " 1 r 20 0 1 1 1 S 99.0 9.0 0:00.1 old\n\ny\n" + head +
  " 10 r 20 0 1 1 1 S 5.0 8.0 0:00.1 Web Content\n 11 r 20 0 1 1 1 R 50.0 1.0 0:00.1 brave\n 12 r 20 0 1 1 1 R 1.0 0.1 0:00.1 top\n"
const l = parse(out)
assert.deepStrictEqual(l.map(p => p.name), ["Web Content", "brave"])
assert.strictEqual(view(l, "", "cpu", 8)[0].pid, 11)
assert.strictEqual(view(l, "", "mem", 8)[0].pid, 10)
assert.strictEqual(view(l, "WEB", "cpu", 8).length, 1)
assert.strictEqual(view(l, "11", "cpu", 8)[0].name, "brave")
assert.deepStrictEqual(parse("10:777\n12:9\n" + out).map(p => p.id), ["10:777", ""])
console.log("ok")
