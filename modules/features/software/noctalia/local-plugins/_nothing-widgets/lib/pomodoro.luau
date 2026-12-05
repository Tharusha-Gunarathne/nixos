--!strict
-- Focus timer state machine. Times are os.time() seconds; state is a plain
-- table so it can live in noctalia.state across re-renders.
local M = {}

export type State = {
  phase: string, running: boolean, rounds: number,
  focus: number, rest: number, startedAt: number, elapsed: number,
}

local function length(s: State): number
  return (s.phase == "focus" and s.focus or s.rest) * 60
end

function M.new(cfg: { focus: number, rest: number }): State
  return { phase = "focus", running = false, rounds = 0, focus = cfg.focus, rest = cfg.rest,
    startedAt = 0, elapsed = 0 }
end

local function spent(s: State, now: number): number
  return s.elapsed + (s.running and (now - s.startedAt) or 0)
end

function M.remaining(s: State, now: number): number
  return math.max(0, length(s) - spent(s, now))
end

function M.fraction(s: State, now: number): number
  return math.clamp(spent(s, now) / length(s), 0, 1)
end

function M.toggle(s: State, now: number): State
  local n = table.clone(s)
  if n.running then
    n.elapsed = spent(s, now)
    n.running = false
  else
    n.startedAt = now
    n.running = true
  end
  return n
end

function M.tick(s: State, now: number): State
  if not s.running or M.remaining(s, now) > 0 then return s end
  local n = table.clone(s)
  if n.phase == "focus" then
    n.rounds += 1
    n.phase = "rest"
    n.running = true
  else
    n.phase = "focus"
    n.running = false
  end
  n.elapsed = 0
  n.startedAt = now
  return n
end

function M.skip(s: State, now: number): State
  local n = table.clone(s)
  if n.phase == "focus" then n.rounds += 1 end
  n.phase = n.phase == "focus" and "rest" or "focus"
  n.running = false
  n.elapsed = 0
  n.startedAt = now
  return n
end

function M.reset(s: State, now: number): State
  local n = table.clone(s)
  n.phase = "focus"
  n.running = false
  n.elapsed = 0
  n.startedAt = now
  return n
end

return M
