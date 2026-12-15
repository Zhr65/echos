/*
 * @name Echos 内置音源
 * @description Echos 自建聚合音源：网易云 / QQ / 酷狗多源并行搜索，直连上游 CDN。
 * @version 1.0.0
 * @author Echos
 * @homepage https://github.com/Zhr65/echos
 *
 * 这是一个预置的 LX Music 自定义音源，用户无需导入即可使用。
 * 它把请求转发到 Echos 的自建音源服务，由服务端完成多源搜索、
 * 去重与播放地址解析，客户端只负责发起请求。
 */
'use strict'

const SERVER = 'http://47.109.90.1:8001'
const TOKEN = '24f1bd1d50e2e9a74c8463ac'
const TIMEOUT = 30000

/**
 * 带鉴权与超时的 GET。lx.request 的回调形式为 (err, response, body)。
 *
 * JavaScriptCore 没有 URL / URLSearchParams 全局对象，所以查询串手工拼。
 */
function get(path, query) {
  return new Promise((resolve, reject) => {
    let address = SERVER + path
    const pairs = []
    for (const key in query) {
      if (query[key] !== undefined && query[key] !== null) {
        pairs.push(encodeURIComponent(key) + '=' + encodeURIComponent(String(query[key])))
      }
    }
    if (pairs.length) address += '?' + pairs.join('&')
    lx.request(
      address,
      {
        method: 'GET',
        timeout: TIMEOUT,
        headers: {
          Authorization: 'Bearer ' + TOKEN,
          Accept: 'application/json',
        },
      },
      (err, response, body) => {
        if (err) return reject(err)
        if (!response || response.statusCode < 200 || response.statusCode >= 300) {
          return reject(new Error('HTTP ' + (response ? response.statusCode : '?')))
        }
        resolve(body)
      }
    )
  })
}

/**
 * 歌曲名与歌手，用于在自建服务里定位同一首歌。
 */
function queryOf(info) {
  const name = info.name || info.songname || ''
  const singer = info.singer || info.singerName || ''
  return {
    q: [name, singer].filter(Boolean).join(' ').trim() || name,
    type: 'songs',
    limit: 5,
    offset: 0,
  }
}

/**
 * 在自建服务里搜索，取最贴近的一首。返回其 id 与展示信息。
 */
async function searchTrack(info) {
  const data = await get('/api/search', queryOf(info))
  const songs = (data && data.songs) || []
  if (!songs.length) throw new Error('自建音源没有找到这首歌')
  const name = (info.name || '').trim()
  const singer = (info.singer || '').trim()
  // 同名时优先歌手完全匹配的
  let picked = songs[0]
  if (singer) {
    const exact = songs.find(
      (s) => s.artists && s.artists.indexOf(singer.split('、')[0]) >= 0
    )
    if (exact) picked = exact
  }
  return picked
}

/**
 * 取播放地址。服务端返回上游 CDN 直链。
 */
async function playURL(info) {
  const track = await searchTrack(info)
  const data = await get('/api/play/' + track.id, { quality: 'exhigh' })
  const url = data && data.url
  if (!url) throw new Error('自建音源没有返回播放地址')
  return url
}

// 注册平台能力：网易云 / QQ / 酷狗 / 酷我都支持，音质按服务端实际提供。
lx.on(lx.EVENT_NAMES.request, ({ source, action, info }) => {
  if (action !== 'musicUrl') return Promise.reject(new Error('不支持的操作'))
  return playURL(info)
})

lx.send(lx.EVENT_NAMES.inited, {
  sources: {
    wy: {
      name: 'Echos 聚合',
      type: 'music',
      actions: ['musicUrl'],
      qualitys: ['128k', '320k', 'flac'],
    },
    tx: {
      name: 'Echos 聚合',
      type: 'music',
      actions: ['musicUrl'],
      qualitys: ['128k', '320k', 'flac'],
    },
    kg: {
      name: 'Echos 聚合',
      type: 'music',
      actions: ['musicUrl'],
      qualitys: ['128k', '320k'],
    },
    kw: {
      name: 'Echos 聚合',
      type: 'music',
      actions: ['musicUrl'],
      qualitys: ['128k', '320k'],
    },
  },
})
