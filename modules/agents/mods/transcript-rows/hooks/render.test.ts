import type { On } from 'claude-code'
import { expect, test } from 'claude-code/testing'

type Ctx = Parameters<Parameters<typeof test>[1]>[0]
type Node = string | { children?: Node[]; props?: { label?: string } }

const words = (node: Node | undefined): string => (typeof node === 'string' ? node : (node?.children ?? []).map(words).join(''))

const session = async ($: Ctx, on: On, name: string) => {
  on('session.start', async (_$, e) => e)
  on('process.run', async () => ({ value: { exitCode: 0, stdout: `${name}\n`, stderr: '' } }) as never)
  on('store.get', async () => ({ value: undefined }) as never)
  await $.session.start({ cwd: '/w', surface: 'terminal', isInteractive: true })
}

const raw = async ($: Ctx, component: string, props: Record<string, unknown>) =>
  JSON.stringify(await ($.ui as never as { render: (e: unknown) => Promise<Node> }).render({ surface: 'terminal', component, props }))

const draw = async ($: Ctx, component: string, props: Record<string, unknown>) =>
  words((await ($.ui as never as { render: (e: unknown) => Promise<Node> }).render({ surface: 'terminal', component, props })) as Node)

const call = (i: number, isErrored = false) => ({ tool: 'Bash', tool_use_id: `t${i}`, input: { command: `ls ${i}` }, isErrored })
const group = (calls: ReturnType<typeof call>[], more: Record<string, unknown> = {}) => ({ calls, isExpanded: false, isActive: false, isCallsOnly: true, ...more })
const six = [1, 2, 3, 4, 5, 6].map(i => call(i))

test("an orchestrator's group of calls is one count", async ($, on) => {
  await session($, on, 'orchestrator-arena')
  const text = await draw($, 'ToolGroup', group(six))
  expect(text).toBe('· 6 moves')
  expect(await draw($, 'ToolGroup', group(six, { isActive: true }))).toBe('· 6 moves (running)')
})

test("a failed call keeps its row under the orchestrator's count, however many fail", async ($, on) => {
  await session($, on, 'orchestrator-arena')
  expect(await draw($, 'ToolGroup', group([call(1), call(2, true), call(3)]))).toContain('· 3 moves')
  expect(await draw($, 'ToolGroup', group([call(1), call(2, true), call(3)]))).toContain('Bash ls 2 (failed)')
  const many = Array.from({ length: 15 }, (_, i) => call(i, true))
  const text = await draw($, 'ToolGroup', group(many))
  expect(text.match(/\(failed\)/g)).toHaveLength(15)
})

test("an orchestrator's standalone call is one move and its result draws nothing", async ($, on) => {
  await session($, on, 'orchestrator')
  expect(await draw($, 'ToolUse', { tool: 'Bash', tool_use_id: 'u1', input: { command: 'ls' }, isRunning: false })).toBe('· 1 move')
  expect(await draw($, 'ToolUse', { tool: 'Bash', tool_use_id: 'u2', input: { command: 'ls' }, isRunning: true })).toBe('· 1 move (running)')
  expect(await draw($, 'ToolResult', { tool_use_id: 'u1', output: 'files' })).toBe('')
})

test("a call that fails after it was folded gets its own result back", async ($, on) => {
  await session($, on, 'orchestrator')
  const props = { tool: 'WebFetch', tool_use_id: 'w1', input: { url: 'x' } }
  expect(await draw($, 'ToolUse', { ...props, isRunning: true })).toBe('· 1 move (running)')
  await draw($, 'ToolUse', { ...props, isErrored: true })
  const own = await raw($, 'ToolResult', { tool_use_id: 'never-folded', output: 'Error: 404' })
  expect(await raw($, 'ToolResult', { tool_use_id: 'w1', output: 'Error: 404' })).toBe(own)
  await draw($, 'ToolUse', { ...props, tool_use_id: 'w2', isRunning: true })
  expect(await raw($, 'ToolResult', { tool_use_id: 'w2', output: 'Error: 404' })).not.toBe(own)
})

test('expanded, the rows are as they were', async ($, on) => {
  await session($, on, 'orchestrator-arena')
  expect(await draw($, 'ToolGroup', group(six, { isExpanded: true }))).not.toContain('moves')
})

test('in another session the rows are as they were', async ($, on) => {
  await session($, on, 'work')
  const text = await draw($, 'ToolGroup', group(six))
  expect(text).not.toContain('moves')
  expect(text).toContain('Bash ls 6')
})
