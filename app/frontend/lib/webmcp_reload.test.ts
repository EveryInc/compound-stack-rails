// Drives Inertia's real router over a fake HTTP client, because the point of
// the reloader is what Inertia does to visits that overlap it.
import { http, HttpCancelledError, type HttpRequestConfig, type HttpResponse, type Page, router } from '@inertiajs/core'
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest'
import { createPropsReloader, type PropsReloader } from './webmcp_reload'

interface Sent {
  config: HttpRequestConfig
  respond: (props: Record<string, unknown>, page?: Partial<Page>) => Promise<void>
  respondRaw: (response: Partial<HttpResponse>) => Promise<void>
  fail: () => Promise<void>
}

type Swap = { page: Page; preserveState: boolean }

let sent: Sent[] = []
let swaps: Swap[] = []
let reloader: PropsReloader

const settle = () => vi.advanceTimersByTimeAsync(10)
const coalesced = () => vi.advanceTimersByTimeAsync(160)
const shown = () => swaps[swaps.length - 1]!
const url = (request: Sent) => new URL(request.config.url).pathname + new URL(request.config.url).search
const aborted = (request: Sent) => request.config.signal!.aborted

function pageAt(path: string, props: Record<string, unknown> = {}): Page {
  return {
    component: 'notes/index',
    url: path,
    version: '1',
    flash: {},
    rescuedProps: [],
    clearHistory: false,
    encryptHistory: false,
    rememberedState: {},
    ...{ props: { errors: {}, ...props } },
  } as unknown as Page
}

beforeAll(() => {
  vi.useFakeTimers()
  window.scrollTo = vi.fn() as unknown as typeof window.scrollTo
  http.setClient({
    request: (config) =>
      new Promise<HttpResponse>((resolve, reject) => {
        config.signal!.addEventListener('abort', () => reject(new HttpCancelledError()))
        const respondRaw = async (response: Partial<HttpResponse>) => {
          resolve({ status: 200, data: '', headers: {}, ...response })
          await settle()
        }
        sent.push({
          config,
          respondRaw,
          respond: (props, page = {}) =>
            respondRaw({
              headers: { 'x-inertia': 'true' },
              data: JSON.stringify({
                ...pageAt(new URL(config.url).pathname + new URL(config.url).search, props),
                ...page,
              }),
            }),
          fail: async () => {
            reject(new TypeError('Failed to fetch'))
            await settle()
          },
        })
      }),
  })
  router.init({
    initialPage: pageAt('/'),
    resolveComponent: (name) => name as never,
    swapComponent: async ({ page, preserveState }) => {
      swaps.push({ page, preserveState })
    },
  })
})

afterAll(() => {
  vi.useRealTimers()
})

beforeEach(async () => {
  await settle()
  reloader = createPropsReloader(router)
  router.visit('/notes')
  await settle()
  await sent[sent.length - 1]!.respond({ notes: ['old'] })
  sent = []
})

afterEach(async () => {
  reloader.dispose()
  router.cancelAll()
  await settle()
  sent = []
})

describe('createPropsReloader', () => {
  it('reloads the current page, keeping component state and scroll', async () => {
    const scrollTo = vi.mocked(window.scrollTo)
    scrollTo.mockClear()

    reloader.request()
    await coalesced()
    expect(sent.map(url)).toEqual(['/notes'])
    expect(sent[0]!.config.headers!['X-Inertia-Partial-Component']).toBeUndefined()

    await sent[0]!.respond({ notes: ['new'] })
    expect(shown().page.props.notes).toEqual(['new'])
    expect(shown().preserveState).toBe(true)
    expect(scrollTo).not.toHaveBeenCalled()
  })

  it('coalesces writes close together into one reload', async () => {
    reloader.request()
    reloader.request()
    await settle()
    reloader.request()
    await coalesced()
    expect(sent).toHaveLength(1)
  })

  it('reloads again for a write that lands while a reload is in flight', async () => {
    reloader.request()
    await coalesced()
    reloader.request()
    await coalesced()
    expect(sent).toHaveLength(1)

    await sent[0]!.respond({ notes: ['first'] })
    await coalesced()
    expect(sent).toHaveLength(2)
    await sent[1]!.respond({ notes: ['second'] })
    expect(shown().page.props.notes).toEqual(['second'])

    await coalesced()
    expect(sent).toHaveLength(2)
  })

  it.each([
    ['a visit', () => router.visit('/other')],
    ['a form submit', () => router.post('/notes', { title: 'x' })],
    ['an async form submit', () => router.post('/notes', { title: 'x' }, { async: true })],
    ['a partial reload', () => router.reload({ only: ['notes'] })],
  ])('waits for %s in flight, never cancelling it', async (_name, start) => {
    start()
    await settle()
    reloader.request()
    await coalesced()
    expect(sent).toHaveLength(1)
    expect(aborted(sent[0]!)).toBe(false)

    await sent[0]!.respond({ notes: ['theirs'] }, { url: '/notes' })
    expect(shown().page.props.notes).toEqual(['theirs'])
    await coalesced()
    expect(sent).toHaveLength(2)
  })

  it.each([
    ['a visit', () => router.visit('/other'), '/other'],
    ['a form submit', () => router.post('/notes', { title: 'x' }), '/notes'],
    ['an async form submit', () => router.post('/notes', { title: 'x' }, { async: true }), '/notes'],
    ['a partial reload with new params', () => router.reload({ only: ['notes'], data: { q: 'x' } }), '/notes?q=x'],
  ])('gives way to %s that starts during the reload, then reloads', async (_name, start, landed) => {
    reloader.request()
    await coalesced()
    start()
    await settle()
    expect(aborted(sent[0]!)).toBe(true)
    expect(aborted(sent[1]!)).toBe(false)

    await coalesced()
    expect(sent).toHaveLength(2)

    await sent[1]!.respond({ notes: ['theirs'] }, { url: landed })
    expect(shown().page.url).toBe(landed)
    await coalesced()
    expect(sent).toHaveLength(3)
    expect(url(sent[2]!)).toBe(landed)
  })

  it('does not put back the query string a client-side visit changed', async () => {
    reloader.request()
    await coalesced()
    router.replace({ url: '/notes?tab=b' })
    await settle()
    expect(aborted(sent[0]!)).toBe(true)

    await coalesced()
    expect(url(sent[1]!)).toBe('/notes?tab=b')
  })

  it('does not overwrite a same-URL partial reload that starts during it', async () => {
    reloader.request()
    await coalesced()
    router.reload({ only: ['details'] })
    await settle()
    expect(sent.map(aborted)).toEqual([true, false])

    await sent[1]!.respond({ details: 'fetched by user' })
    await sent[0]!.respond({ notes: ['stale'] })
    expect(shown().page.props).toMatchObject({ notes: ['old'], details: 'fetched by user' })

    await coalesced()
    expect(sent).toHaveLength(3)
  })

  it('does not cancel itself when a before listener changes the visit URL', async () => {
    const off = router.on('before', ({ detail: { visit } }) => {
      visit.url.searchParams.set('v', '1')
    })
    reloader.request()
    await coalesced()
    off()
    await coalesced()
    expect(sent.map(url)).toEqual(['/notes?v=1'])
    expect(aborted(sent[0]!)).toBe(false)
  })

  it('does not cancel itself when the address ends in a bare "?"', async () => {
    router.replace({ url: '/notes?' })
    await settle()
    reloader.request()
    await coalesced()
    await coalesced()
    expect(sent).toHaveLength(1)
    expect(aborted(sent[0]!)).toBe(false)
  })

  it('keeps going when a prefetch starts during it', async () => {
    reloader.request()
    await coalesced()
    router.prefetch('/other', {}, { cacheFor: 1000 })
    await settle()
    expect(sent.map(aborted)).toEqual([false, false])
    await sent[1]!.respond({})
  })

  it('stops retrying when every attempt is cancelled, until the next write', async () => {
    const off = router.on('start', () => router.cancelAll())
    reloader.request()
    await vi.advanceTimersByTimeAsync(1200)
    off()
    expect(sent).toHaveLength(6) // the first attempt and five retries

    reloader.request()
    await coalesced()
    expect(sent).toHaveLength(7)
    router.reload({ only: ['notes'] })
    await settle()
    expect(aborted(sent[6]!)).toBe(true)
    await sent[7]!.respond({ notes: ['theirs'] })
    await coalesced()
    expect(sent).toHaveLength(9) // retried: the write brought a new budget
  })

  describe('a 409 location response', () => {
    const conflict = { status: 409, headers: { 'x-inertia-location': 'http://localhost:3000/notes' } }
    let vetoed: boolean[]
    let off: () => void

    beforeEach(() => {
      vetoed = []
      // Registered after the reloader's listener; always prevented, as jsdom cannot navigate.
      off = router.on('location', (event) => {
        vetoed.push(event.defaultPrevented)
        return false
      })
    })
    afterEach(() => off())

    it('to the reload does not load the page, but to the next visit does', async () => {
      reloader.request()
      await coalesced()
      await sent[0]!.respondRaw(conflict)
      await coalesced()
      expect(sent).toHaveLength(1)

      router.visit('/notes')
      await settle()
      await sent[1]!.respondRaw(conflict)
      expect(vetoed).toEqual([true, false])
    })

    it('to a visit still loads the page after every attempt of the reload was cancelled', async () => {
      const cancel = router.on('start', () => router.cancelAll())
      reloader.request()
      await coalesced()
      cancel()
      reloader.stop()

      router.visit('/notes')
      await settle()
      await sent[sent.length - 1]!.respondRaw(conflict)
      expect(vetoed).toEqual([false])
    })
  })

  it('keeps the validation errors on the page', async () => {
    router.post('/notes', { title: '' })
    await settle()
    await sent[0]!.respond({ notes: ['old'], errors: { title: "can't be blank" } }, { url: '/notes' })

    reloader.request()
    await coalesced()
    await sent[1]!.respond({ notes: ['new'] })
    expect(shown().page.props.notes).toEqual(['new'])
    expect(shown().page.props.errors).toEqual({ title: "can't be blank" })
  })

  it('does not carry errors onto another component', async () => {
    router.post('/notes', { title: '' })
    await settle()
    await sent[0]!.respond({ errors: { title: "can't be blank" } }, { url: '/notes' })

    reloader.request()
    await coalesced()
    await sent[1]!.respond({}, { component: 'sessions/new', url: '/session/new' })
    expect(shown().page.component).toBe('sessions/new')
    expect(shown().page.props.errors).toEqual({})
  })

  it('fails silently, and the next write reloads again', async () => {
    const onException = vi.fn()
    const off = [router.on('httpException', onException), router.on('networkError', onException)]

    reloader.request()
    await coalesced()
    await sent[0]!.respondRaw({ status: 500, data: '<h1>boom</h1>' })
    expect(document.querySelector('dialog')).toBeNull()

    reloader.request()
    await coalesced()
    await sent[1]!.fail()

    reloader.request()
    await coalesced()
    expect(sent).toHaveLength(3)
    expect(onException).not.toHaveBeenCalled()
    off.forEach((stop) => stop())
  })

  it('survives a before listener that vetoes the reload', async () => {
    const off = router.on('before', () => false)
    reloader.request()
    await coalesced()
    expect(sent).toHaveLength(0)
    off()

    reloader.request()
    await coalesced()
    expect(sent).toHaveLength(1)
  })

  it('stop cancels the reload without a retry, and the next write reloads again', async () => {
    reloader.request()
    await coalesced()
    reloader.stop()
    await coalesced()
    expect(sent).toHaveLength(1)
    expect(aborted(sent[0]!)).toBe(true)

    reloader.request()
    await coalesced()
    expect(sent).toHaveLength(2)
  })

  it('dispose drops a pending reload and cancels one in flight', async () => {
    reloader.request()
    await coalesced()
    reloader.request()
    reloader.dispose()
    await coalesced()
    expect(sent).toHaveLength(1)
    expect(aborted(sent[0]!)).toBe(true)
  })
})
