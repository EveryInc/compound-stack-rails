// @vitest-environment node
import { build, type Rolldown } from 'vite'
import { describe, expect, it } from 'vitest'

// Builds with the real vite.config.ts and writes nothing. Any module or
// external import that only tests use must stay out of what ships.
const TEST_ONLY = /\.(test|spec)\.[jt]sx?$|(^|\/)(vitest|@vitest|@testing-library)(\/|$)/

async function bundledModules(ssr: boolean) {
  const result = (await build({
    configFile: 'vite.config.ts',
    logLevel: 'silent',
    build: { ssr, write: false },
  })) as Rolldown.RolldownOutput
  const chunks = result.output.filter((output) => output.type === 'chunk')

  return chunks.flatMap((chunk) => [
    ...chunk.moduleIds,
    ...chunk.imports,
    ...chunk.dynamicImports,
  ])
}

describe.each([
  ['client', false],
  ['ssr', true],
])('%s bundle', (_name, ssr) => {
  it('ships the pages without their tests or the testing libraries', async () => {
    const modules = await bundledModules(ssr)

    expect(modules.filter((id) => TEST_ONLY.test(id))).toEqual([])
    expect(modules).toContainEqual(
      expect.stringMatching(/app\/frontend\/pages\/home\/index\.tsx$/),
    )
    expect(modules).toContainEqual(
      expect.stringMatching(/app\/frontend\/pages\/auth\/sign_in\.tsx$/),
    )
  }, 60_000)
})
