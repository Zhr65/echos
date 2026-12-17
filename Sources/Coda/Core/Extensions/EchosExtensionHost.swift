import Foundation
import JavaScriptCore

/// 装入每个扩展 JSContext 的宿主垫片（纯 JavaScript）。
/// 提供 `globalThis.echos`：request / storage / on / toast / log / reorder。
/// 由 Echos 自己维护，不兼容 LX 脚本（那是 CustomSource 的领域）。
enum EchosExtensionHost {
    static let script = #"""
'use strict'
globalThis.__echos_hostsetup__ = () => {
  const host = globalThis.__echos_host__
  delete globalThis.__echos_host__
  const pending = new Map()
  let requestSeq = 1
  const listeners = {}

  const hostObj = {
    log(message) { try { host.log(String(message)) } catch (_) {} },
    toast(message) { try { host.toast(String(message)) } catch (_) {} },
    storage: {
      get(key) { try { return host.storageGet(String(key)) } catch (_) { return null } },
      set(key, value) { try { host.storageSet(String(key), String(value)) } catch (_) {} },
    },
    request(url, options) {
      const id = String(requestSeq++)
      const opts = options || {}
      return new Promise((resolve, reject) => {
        pending.set(id, { resolve, reject })
        try {
          host.request(JSON.stringify({
            id, url: String(url),
            method: opts.method || 'GET',
            headers: opts.headers || {},
            body: opts.body == null ? '' : String(opts.body),
            timeout: Number(opts.timeout) || 15,
          }))
        } catch (e) { pending.delete(id); reject(e) }
      })
    },
    on(event, handler) {
      if (typeof handler !== 'function') return
      if (!listeners[event]) listeners[event] = []
      listeners[event].push(handler)
    },
    reorder(list) {
      if (typeof globalThis.__echos_user_reorder__ === 'function') {
        try { return globalThis.__echos_user_reorder__(list) } catch (_) { return null }
      }
      return null
    },
  }
  try { Object.freeze(hostObj.storage) } catch (_) {}
  Object.defineProperty(globalThis, 'echos', { value: hostObj, writable: false, configurable: false, enumerable: true })

  Object.defineProperty(globalThis, '__echos_emit__', {
    enumerable: false, configurable: false, writable: false,
    value: (event, json) => {
      const list = listeners[event]
      if (!list || !list.length) return
      let payload = null
      try { payload = JSON.parse(json) } catch (_) { return }
      for (const fn of list) {
        try { fn(payload) } catch (e) { host.log('listener error: ' + e) }
      }
    },
  })
  Object.defineProperty(globalThis, '__echos_reorder__', {
    enumerable: false, configurable: false, writable: false,
    value: (json) => {
      let payload = null
      try { payload = JSON.parse(json) } catch (_) { return null }
      if (typeof globalThis.__echos_user_reorder__ === 'function') {
        try { return globalThis.__echos_user_reorder__(payload) } catch (e) { host.log('reorder error: ' + e) }
      }
      return null
    },
  })
  Object.defineProperty(globalThis, '__echos_request_done__', {
    enumerable: false, configurable: false, writable: false,
    value: (json) => {
      let payload = null
      try { payload = JSON.parse(json) } catch (_) { return }
      const entry = payload && pending.get(payload.id)
      if (!entry) return
      pending.delete(payload.id)
      if (payload.ok) entry.resolve(payload.body)
      else entry.reject(new Error(payload.error || ('HTTP ' + payload.status)))
    },
  })
}
"""#
}
