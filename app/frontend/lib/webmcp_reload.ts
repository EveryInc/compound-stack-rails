import type { router as inertiaRouter } from '@inertiajs/react'

type Router = Pick<typeof inertiaRouter, 'on' | 'reload'>

export interface PropsReloader {
  /** Ask for fresh props. Returns at once; requests close together share one reload. */
  request: () => void
  dispose: () => void
}

/** Long enough to gather a burst of tool calls and let a finished visit's page land. */
const COALESCE_MS = 100

/**
 * Reloads the page's props in the background without disturbing the user.
 *
 * `router.reload` is an async visit, so Inertia never interrupts a sync visit
 * for it. The reverse still bites: a reload that overlaps a visit can land last
 * and put back the older props, query string or errors, and on @inertiajs/core
 * 3.7 starting one cancels other async visits when the address bar and the page
 * URL differ. So a reload starts only when no visit is in flight, and one that
 * a user's visit overtakes is cancelled and tried again once that visit is done.
 */
export function createPropsReloader(router: Router): PropsReloader {
  const visits = new Set<object>()
  let timer: ReturnType<typeof setTimeout> | undefined
  let wanted = false
  let own: { href: string; cancel: () => void } | null = null
  let shown: { component: string; errors: object } | null = null

  function request(): void {
    wanted = true
    timer ??= setTimeout(run, COALESCE_MS)
  }

  function retry(): void {
    if (wanted) request()
  }

  function run(): void {
    timer = undefined
    // Whatever is in flight calls `retry` when it finishes.
    if (!wanted || own || visits.size > 0) return
    wanted = false

    router.reload({
      onCancelToken: (token) => {
        own = { href: window.location.href.split('#')[0]!, cancel: token.cancel }
      },
      onCancel: () => {
        wanted = true
      },
      onFinish: () => {
        own = null
        retry()
      },
      // Inertia's `preserveErrors` only works on partial reloads. This one is
      // full, so it carries the errors on screen over itself.
      onBeforeUpdate: (page) => {
        if (!shown || shown.component !== page.component) return
        if (Object.keys(page.props.errors ?? {}).length > 0) return
        page.props.errors = shown.errors as typeof page.props.errors
      },
      // The user did not ask for this request, so its failure is not theirs to see.
      onHttpException: () => false,
      onNetworkError: () => false,
    })
  }

  function remember(page: { component: string; props: { errors?: object } }): void {
    shown = { component: page.component, errors: page.props.errors ?? {} }
  }

  const listeners = [
    router.on('start', ({ detail: { visit } }) => {
      visits.add(visit)
      // A background GET of the same URL (this reload, a poll, deferred props) is no conflict.
      const background = visit.async && visit.method === 'get' && visit.url.href.split('#')[0] === own?.href
      if (!visit.prefetch && !background) own?.cancel()
    }),
    router.on('finish', ({ detail: { visit } }) => {
      if (visits.delete(visit)) retry()
    }),
    router.on('beforeUpdate', ({ detail: { page } }) => remember(page)),
    router.on('navigate', ({ detail: { page } }) => remember(page)),
    // `router.push`/`replace` start no request. On 3.7 a reload sent before one
    // would put the old query string back.
    router.on('clientVisit', ({ detail: { page } }) => {
      remember(page)
      own?.cancel()
    }),
  ]

  return {
    request,
    dispose() {
      listeners.forEach((stop) => stop())
      own?.cancel()
      wanted = false
      clearTimeout(timer)
    },
  }
}
