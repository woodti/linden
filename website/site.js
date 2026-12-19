const copy = document.querySelector('#copy')
if (copy) {
  const label = copy.textContent
  let reset
  copy.addEventListener('click', async () => {
    const code = copy.previousElementSibling
    try {
      await navigator.clipboard.writeText(code.textContent)
      copy.textContent = label === 'Copy' ? 'Copied' : '已复制'
    } catch {
      const range = document.createRange()
      range.selectNodeContents(code)
      const selection = getSelection()
      selection.removeAllRanges()
      selection.addRange(range)
      copy.textContent = '⌘C'
    }
    clearTimeout(reset)
    reset = setTimeout(() => { copy.textContent = label }, 1800)
  })
  fetch('/linden/api/release.json').then(r => r.json()).then(info => {
    if (!info.tag || !info.sha256) return
    document.querySelector('[data-version]').textContent = info.tag
    document.querySelector('[data-sha]').textContent = info.sha256
  }).catch(() => {})
}
