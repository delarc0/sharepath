const samples = document.querySelectorAll('article')
const links = document.querySelectorAll('nav a')

function selectSample() {
  const active = Array.from(samples).find(panel => '#' + panel.id === location.hash) || samples[0]
  for (const panel of samples) panel.hidden = panel !== active
  for (const link of links) {
    if (link.hash === '#' + active.id) link.setAttribute('aria-current', 'true')
    else link.removeAttribute('aria-current')
  }
}

selectSample()
document.querySelector('main').classList.add('ready')
window.addEventListener('hashchange', selectSample)
for (const link of links) {
  link.addEventListener('click', event => {
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return
    event.preventDefault()
    if (link.hash !== location.hash) history.pushState(null, '', link.hash)
    selectSample()
  })
}
window.addEventListener('popstate', selectSample)

const statusLine = document.querySelector('[role=status]')
let timer
for (const button of document.querySelectorAll('[data-copy]')) {
  button.hidden = !navigator.clipboard?.writeText
  button.addEventListener('click', async () => {
    const report = button.dataset.copy === 'report'
    try {
      const url = new URL(document.querySelector('link[rel=canonical]').href)
      url.hash = document.querySelector('nav [aria-current]').hash
      await navigator.clipboard.writeText(report ? document.querySelector('#report').textContent : url.href)
      statusLine.textContent = report ? 'Sample report copied' : 'Link copied'
    } catch {
      statusLine.textContent = report ? 'Select the report to copy it manually.' : 'Copy the address from your browser.'
    }
    clearTimeout(timer)
    timer = setTimeout(() => { statusLine.textContent = '' }, 3000)
  })
}
