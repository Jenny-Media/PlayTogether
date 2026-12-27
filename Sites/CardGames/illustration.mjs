// Original playing cards. All geometry stays in viewBox units as the fan scales.
const suits = {
  spade:'M0 -48C-12 -29 -43 -15 -43 8C-43 35 -17 38 -5 22Q-6 37 -18 45H18Q6 37 5 22C17 38 43 35 43 8C43 -15 12 -29 0 -48Z',
  heart:'M0 44C-20 21 -45 5 -45 -17C-45 -43 -14 -52 0 -28C14 -52 45 -43 45 -17C45 5 20 21 0 44Z',
  club:'M0 -46C-23 -46 -28 -22 -15 -9C-48 -17 -55 29 -25 30Q-12 30 -5 20Q-6 36 -18 44H18Q6 36 5 20C24 48 64 -3 27 -10L15 -9C28 -22 23 -46 0 -46Z',
  diamond:'M0 -48L36 0 0 48 -36 0Z'
}
const gold='#ca9146'
const ring=(n,draw)=>Array.from({length:n},(_,i)=>`<g transform="rotate(${360*i/n})">${draw(i)}</g>`).join('')
const separator=`<path d="M-81 0h62m38 0h62M-13 0L0 -5 13 0 0 5z" fill="none" stroke="${gold}" stroke-width="1.4"/>`
function face(rank,suit,a,y,red=false){
  const ink=red?'#bd382e':'#102e38'
  const pip=`<path fill="${ink}" d="${suits[suit]}"/>`
  const label=`<g transform="translate(-99 -142)"><text text-anchor="middle" font-family="Georgia,serif" font-size="44" font-weight="bold" fill="${ink}" y="6">${rank}</text><g transform="translate(0 30) scale(.32)">${pip}</g></g>`
  const corner=`<path fill="none" stroke="${gold}" stroke-width="1.5" d="M-54 -166H83Q82 -142 108 -142V-67M-53 -160H76Q77 -137 102 -136V-67"/><path fill="${gold}" d="M103 -167l5 8 -5 9 -5 -9z"/>`
  const ace=rank==='A'
  return `<g transform="rotate(${a} 360 620) translate(360 ${y})">
    <rect x="-127" y="-182" width="254" height="370" rx="17" fill="#c5b493" stroke="#112b26" stroke-opacity=".35"/>
    <rect x="-127" y="-186" width="254" height="370" rx="17" fill="url(#paper)" stroke="#faf4dd" stroke-width="2"/>
    <rect x="-119" y="-178" width="238" height="354" rx="12" stroke="#cfad70" stroke-width="1.3" fill="none"/>
    ${corner}${label}<g transform="rotate(180)">${corner}${label}</g>
    <circle r="92" fill="none" stroke="#d4b97f" stroke-width="1.5" stroke-dasharray="1 5"/>
    ${ring(48,i=>`<path d="M0 -${i%2?78:84}L1.6 -57H-1.6Z" fill="${gold}"/>`)}
    <g transform="scale(1.48)">${pip}</g>
    ${ace?`<g transform="translate(0 3)" fill="none" stroke="${gold}" stroke-width="1.75">
      <path d="M0 -60C-19 -35 -54 -21 -54 10Q-53 48 -5 14M0 -60C19 -35 54 -21 54 10Q53 48 5 14M0 -48V46"/>
      ${[-1,1].map(d=>`<g transform="scale(${d} 1)"><path d="M0 17Q30 -32 40 3C42 19 18 24 22 8Q24 0 32 6M0 -11Q19 -20 15 -31Q0 -29 0 -11" /><circle cx="31" cy="9" r="3" fill="${gold}"/></g>`).join('')}
      <path fill="${gold}" d="M0 -9l7 10 -7 12 -7 -12z"/></g>`:''}
    <g transform="translate(0 111)">${separator}</g><g transform="translate(0 -111)">${separator}</g>
  </g>`
}
export default `<svg xmlns="http://www.w3.org/2000/svg" width="720" height="600" viewBox="-47 -40 814 680">
<defs>
  <linearGradient id="paper" x1="0" x2="1" y1="0" y2="1"><stop stop-color="#fffef8"/><stop offset="1" stop-color="#f6eccc"/></linearGradient>
  <radialGradient id="shade"><stop stop-opacity=".55"/><stop offset="1" stop-opacity="0"/></radialGradient>
  <filter id="soft" x="-40%" width="180%" y="-40%" height="200%"><feDropShadow dx="-5" dy="12" stdDeviation="10" flood-color="#001e1c" flood-opacity=".48"/></filter>
  <path id="star" d="M0 -18Q2 -2 15 0Q2 2 0 18Q-2 2 -15 0Q-2 -2 0 -18Z" fill="#ffd67e"/>
</defs>
<g fill="none" stroke="#efc379" opacity=".42" transform="translate(360 302)">
<circle r="273" stroke-dasharray="2 7" stroke-width="2"/><circle r="261"/>
<circle r="250" stroke-width=".65"/><circle r="245" stroke-width=".65"/>
${ring(24,()=>'<path d="M0 -252l3 -4 -3 -4 -3 4z" fill="#efc379"/>')}</g>
<ellipse cx="362" cy="505" rx="290" ry="51" fill="url(#shade)"/>
<g filter="url(#soft)">${face('J','diamond',-32,280,true)}</g>
<g filter="url(#soft)">${face('Q','club',-13,252)}</g>
<g filter="url(#soft)">${face('K','heart',6,260,true)}</g>
<g filter="url(#soft)">${face('A','spade',25,289)}</g>
<g><use href="#star" x="101" y="126"/><use href="#star" x="631" y="110"/><use href="#star" x="143" y="468"/><use href="#star" x="577" y="494"/><use href="#star" transform="translate(603 478) scale(.55)"/><use href="#star" transform="translate(80 153) scale(.45)"/></g>
</svg>`
