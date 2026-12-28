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
// CardRules also has instructions outside the catalog. Select by unique
// opening words, so moving a paragraph never moves it to another game.
const view = read(root + 'App/CardHome.swift').split('struct CardRules: View')[1]
const paragraphs = [...view.split('.navigationTitle(game.name)')[0].matchAll(/Text\("([^"]+)"\)/g)].map(m=>m[1])
const exported = new Set()
function paragraph(prefix) {
  const found = paragraphs.filter(text=>text.startsWith(prefix))
  assert.equal(found.length,1,'Expected one CardRules paragraph starting with '+prefix)
  exported.add(found[0])
  return found[0]
}
const bigTwo = ['跟牌必须','不出后','先出完手牌','原班人马','轻点手牌'].map(paragraph)
const tractor = ['首局打 2，以后打庄家','大王最大','跟足首家','领对子时'].map(paragraph)
const level = paragraph('首局打 2，以后按上局')
const beat = paragraph('按相同牌型')
const wildRuns = paragraph('顺子、连对和连三不能用王')
const runs = paragraph('顺子、连对和连三都不能用')
assert.equal(exported.size,paragraphs.length,'Unmapped or duplicate CardRules text')

function playKeys(id) {
  if (id === 'nil') return [summary.nil, ...bigTwo]
  const keys = [summary[id], details[id]]
  if (id === 'tractor') keys.push(...tractor)
  else if (id === 'guandan') keys.push(level, beat, wildRuns)
  else if (!['thirteen','goldenFlower'].includes(id)) keys.push(beat, runs)
  if (scoring[id]) keys.push(scoring[id])
  return keys
}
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
      play:playKeys(id).map(tr), switches}
  })
  const file = 'copy/'+lang+'-rules.json'
  const serialized = JSON.stringify(games,null,2)+'\n'
  if(process.argv.includes('--check')) {
    assert.equal(read(file),serialized,'Run node sync-rules.mjs')
    const {faq}=JSON.parse(read('copy/'+lang+'.json'))
    // Lifetime owners have no offer button. Settings works for every access tier.
    assert(faq.some(([,answer])=>answer.includes(tr('设置')) && answer.includes(tr('恢复购买'))
      && !answer.includes(tr('完整版'))),lang+' restore instructions')
    assert(faq.some(([,answer])=>['完整版','体验中','重新获取价格'].every(key=>answer.includes(tr(key)))),
      lang+' price retry instructions')
  }
  else writeFileSync(file,serialized)
}
