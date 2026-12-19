const base = '/linden'
const repo = 'https://github.com/woodti/linden'
async function release(env, origin) {
  try {
    const response = await fetch('https://api.github.com/repos/woodti/linden/releases/latest', {
      headers: { 'User-Agent': 'Linden-Website', Accept: 'application/vnd.github+json' },
      cf: { cacheEverything: true, cacheTtl: 300 },
      signal: AbortSignal.timeout(4500)
    })
    if (!response.ok) throw Error('Release lookup failed')
    const { tag_name: tag, assets } = await response.json()
    const version = tag.replace(/^v/, '')
    const asset = assets.find(a => a.name === 'Linden-' + version + '-arm64.dmg')
    if (!/^v\d+\.\d+\.\d+$/.test(tag) || !/^sha256:[0-9a-f]{64}$/.test(asset?.digest)) throw Error('Invalid release')
    return { version, tag, sha256: asset.digest.slice(7), dmgSizeBytes: asset.size,
      dmgUrl: repo + '/releases/download/' + tag + '/' + asset.name }
  } catch {
    return (await env.ASSETS.fetch(origin + '/release.json')).json()
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    if (url.hostname === 'www.woodui.com' || url.pathname === base) {
      url.hostname = 'woodui.com'
      if (url.pathname === base) url.pathname += '/'
      return Response.redirect(url, 301)
    }
    if (!url.pathname.startsWith(base + '/')) return new Response('Not found', { status: 404 })
    const path = url.pathname.slice(base.length)
    if (path === '/api/release.json' || path === '/download/latest.dmg') {
      const info = await release(env, url.origin)
      return path.endsWith('.dmg') ? Response.redirect(info.dmgUrl, 302)
        : Response.json(info, { headers: { 'Cache-Control': 'public, max-age=300' } })
    }
    if (['/en','/docs','/en/docs'].includes(path)) return Response.redirect(url.origin + url.pathname + '/', 301)
    if (path === '/download/' || path === '/download') return Response.redirect(url.origin + base + '/#download', 302)
    url.pathname = path
    return env.ASSETS.fetch(new Request(url, request))
  }
}
