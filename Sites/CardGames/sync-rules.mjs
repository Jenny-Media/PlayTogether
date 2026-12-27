// Keep the static site independent of Xcode and the Vercel project root.
import {readFileSync, writeFileSync} from 'node:fs'
import {strict as assert} from 'node:assert'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const read = path => readFileSync(path, 'utf8')
const root = '../../Apps/CardGames/'
const source = read(root + 'App/CardCatalog.swift')
const strings = JSON.parse(read(root + 'Resources/Localizable.xcstrings')).strings
const variants = read('../../Games/Card/ChineseCards/Sources/ChineseCards/Deal.swift')
const cases = (from,to) => Object.fromEntries([...source.split('var '+from+':')[1].split(to)[0]
    .matchAll(/case \.?(\w+): (?:GameLanguage\.text\()?"(.+?)"/g)].map(m=>m.slice(1)))
const names = cases('name','var summary')
const summary = cases('summary','var scoring')
summary.nil = source.match(/static var bigTwoRules:[^{]+\{\s*"([^"]+)"/)[1]
const details = cases('details','struct TableSetup')
const scoring = cases('scoring','var details')
const options = Object.fromEntries([...source.matchAll(/case \.(\w+):\s+CardRuleOption\(id: self, title: "(.+?)",\s+custom: "(.+?)",\s+standard: "(.+?)"/g)].map(m=>[m[1],m.slice(2)]))
const rulesets = Object.fromEntries([...variants.matchAll(/case \.(\w+): \[\.standard, ([^\]]+)\]/g)].map(m=>[m[1],m[2].replaceAll('.','').split(', ').filter(x=>x!=='fullWingsCountLast')]))
rulesets.nil = ['lowAce']
const seats = {nil:'4',landlord:'3',runFast:'3',guandan:'4',thirteen:'2–4',tractor:'4',shangyou:'3–6',fiftyK:'4',redTen:'4–5',goldenFlower:'2–6'}
assert.equal(Object.keys(names).length,10)
assert.equal(Object.keys(options).length,11)
for(const lang of ['zh-Hans','zh-Hant','en','es']){
  function tr(key) {
    assert(key && strings[key], 'Missing card string '+key)
    const text = lang === 'zh-Hans' ? key : strings[key].localizations[lang]?.stringUnit.value
    assert(text, lang+' '+key)
    return text
  }
  const games = Object.keys(seats).map(id=>{
    const switches = rulesets[id].map(k=>options[k].map(tr))
    assert(switches.length)
    return {id:id==='nil'?'big-two':id, name:tr(names[id]), seats:seats[id],
      play:[summary[id],details[id],scoring[id]].filter(Boolean).map(tr), switches}
  })
  const file = 'copy/'+lang+'-rules.json'
  const serialized = JSON.stringify(games,null,2)+'\n'
  if(process.argv.includes('--check')) assert.equal(read(file),serialized,'Run node sync-rules.mjs')
  else writeFileSync(file,serialized)
}
