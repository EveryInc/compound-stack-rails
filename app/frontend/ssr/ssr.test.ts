import { expect, it, vi } from 'vitest'
import './ssr'

const calls = vi.hoisted(() => [] as unknown[][])

vi.mock('@inertiajs/react/server', () => ({
  default: (...args: unknown[]) => void calls.push(args),
}))

it('listens on the loopback address only', () => {
  expect(calls).toEqual([
    [expect.any(Function), { host: '127.0.0.1', port: 13714 }],
  ])
})
