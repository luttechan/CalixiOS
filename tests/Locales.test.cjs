const {test} = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const root = path.resolve(__dirname, "../Calix")

function messages(language) {
  const map = new Map()
  const file = path.join(root, language + ".lproj", "Localizable.strings")
  fs.readFileSync(file, "utf8").split(/\r?\n/).forEach((line, i) => {
    const trimmed = line.trim()
    if (!trimmed || trimmed.startsWith("//") || trimmed.startsWith("/*")) return
    const match = trimmed.match(/^("(?:[^"\\]|\\.)*")\s*=\s*("(?:[^"\\]|\\.)*");$/)
    assert.ok(match, language + " line " + (i + 1))
    const key = JSON.parse(match[1])
    const value = JSON.parse(match[2])
    assert.ok(value.trim(), language + " has no translation for " + key)
    assert.ok(!map.has(key), language + " duplicate: " + key)
    map.set(key, value)
  })
  return map
}

function placeholders(value) {
  let ordinal = 0
  return Array.from(value.matchAll(/%(?:(\d+)\$)?(lld|ld|d|@|%)/g))
    .filter(match => match[2] !== "%")
    .map(match => (match[1] || ++ordinal) + ":" + match[2])
    .sort()
}

const en = messages("en")
const ja = messages("ja")
test("English and Japanese share all message keys and format arguments", () => {
  assert.deepEqual([...en.keys()].sort(), [...ja.keys()].sort())
  for (const [key, value] of en) {
    assert.deepEqual(placeholders(value), placeholders(key), "en " + key)
    assert.deepEqual(placeholders(ja.get(key)), placeholders(key), "ja " + key)
  }
})

test("Static Korean SwiftUI labels have English and Japanese messages", () => {
  const missing = new Set()
  const label = /(?:\bText|Label|Button|navigationTitle|TextField|SecureField|Section|accessibilityLabel|accessibilityHint|Toggle|Picker|DatePicker|Stepper|ColorPicker|Menu|DisclosureGroup|GroupBox|confirmationDialog|alert|ProgressView|Link|LocalizedStringKey|ContentUnavailableView|navigationBarTitle|LocalizedStringResource|LabeledContent)\(\s*"([^"\\\n]*[가-힣][^"\\\n]*)"/g
  for (const name of fs.readdirSync(root).filter(name => name.endsWith(".swift"))) {
    const source = fs.readFileSync(path.join(root, name), "utf8")
    for (const [, key] of source.matchAll(label)) {
      if (!en.has(key) || !ja.has(key)) missing.add(name + ": " + key)
    }
  }
  assert.deepEqual([...missing], [])
})

test("Orchard sheets, assistants and pet names can be localized", () => {
  const cottage = fs.readFileSync(path.join(root, "CottageDesk.swift"), "utf8")
  const catalog = fs.readFileSync(path.join(root, "CottageCatalogue.swift"), "utf8")
  const panels = cottage.split("enum CottagePage")[1].split("var id:")[0]
  const fruit = catalog.match(/static let names\s*=\s*\[([^\]]+)\]/)[1]
  const keys = [...(panels + fruit).matchAll(/"([^"]*[가-힣][^"]*)"/g)].map(t => t[1])
  for (const key of ["가나","클로네","iPhone 과수원","Aurora 연동 과수원",...keys]) {
    assert.ok(en.has(key) && ja.has(key), key)
  }
})

