import { router } from '@inertiajs/react'
import { type ReactNode, useCallback, useEffect, useRef, useState } from 'react'
import { getModelContext, registerTools, type WebmcpManifest } from './webmcp'
import { createPropsReloader, type PropsReloader } from './webmcp_reload'

/**
 * Registers the manifest's tools on the browser's model context while
 * `manifest` is non-null, and unregisters them when it becomes null, changes,
 * or the component unmounts. A browser without WebMCP does nothing.
 *
 * The effect keys on the serialized manifest, so a partial reload that re-sends
 * an equal manifest does not re-register (duplicate names reject), and
 * StrictMode's mount→cleanup→mount aborts the first registration before the
 * second runs. Keep `onWrite` stable: a new function re-registers the tools.
 */
export function useWebmcpTools(manifest: WebmcpManifest | null, onWrite?: () => void): void {
  const key = manifest ? JSON.stringify(manifest) : null

  useEffect(() => {
    if (!key) return
    const context = getModelContext()
    if (!context) return

    const controller = new AbortController()
    registerTools(context, JSON.parse(key) as WebmcpManifest, controller.signal, onWrite)
    return () => controller.abort()
  }, [key, onWrite])
}

interface WebmcpProviderProps {
  /** The first page's `webmcp` shared prop: null when signed out. */
  initialManifest: WebmcpManifest | null
  children: ReactNode
}

/**
 * Sits above Inertia's `<App>` and follows every visit's `webmcp` prop, so
 * signing in registers the tools and signing out unregisters them without a
 * full page load and without a persistent layout. A tool that writes reloads the
 * page's props, so the open page does not keep showing what the agent changed.
 */
export default function WebmcpProvider({ initialManifest, children }: WebmcpProviderProps) {
  const [manifest, setManifest] = useState(initialManifest)

  useEffect(
    () =>
      router.on('navigate', (event) => {
        const props = event.detail.page.props as { webmcp?: WebmcpManifest | null }
        setManifest(props.webmcp ?? null)
      }),
    [],
  )

  const reloader = useRef<PropsReloader | null>(null)
  useEffect(() => {
    const current = createPropsReloader(router)
    reloader.current = current
    return () => {
      reloader.current = null
      current.dispose()
    }
  }, [])

  useEffect(() => {
    if (!manifest) reloader.current?.stop()
  }, [manifest])

  useWebmcpTools(
    manifest,
    useCallback(() => reloader.current?.request(), []),
  )

  return <>{children}</>
}
