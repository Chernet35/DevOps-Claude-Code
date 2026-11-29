---
name: subagent
description: Spawn subagents for parallel or delegated work — agent types, isolation modes, prompting patterns, and when to use them.
metadata:
  type: skill
  scope: project
---

# subagent

Spawn a Claude Code subagent to handle complex, multi-step tasks in parallel or to delegate work that would interrupt your main thread. Subagents run independently and report back when finished.

## Usage

```bash
/subagent <prompt>
```

Or use the Agent tool directly by passing a `description` and `prompt`.

## Agent types

| Type | Use case |
|---|---|
| `general-purpose` | Catch-all for any task that doesn't fit a specific agent. Full tool access. |
| `claude` | Works alongside `general-purpose` — same tool access, interchangeable for most tasks. |
| `Explore` | Read-only search agent. Fan-out searches across many files — sweeping directories, naming conventions, locating code by keyword. |
| `Plan` | Software architect agent for designing implementation plans before editing. |
| `claude-code-guide` | Questions about Claude Code (features, hooks, MCP, settings), the Claude API (messages, tool use, caching), or the Agent SDK. |
| `statusline-setup` | Configure the user's Claude Code status line. |

Common one-off types used implicitly via fork: a **fork** (`subagent_type: "fork"`) inherits your full conversation context and runs on the same model — useful when a long-running subtask should continue what you started without repeating setup.

## Parameters

| Parameter | Required | Description |
|---|---|---|
| `description` | Yes | Short (3–5 word) label for the task. |
| `prompt` | Yes | The full task prompt. Brief the agent like a peer — state the goal, what you've ruled out, and which files to read. |
| `subagent_type` | No | Agent type from the table above. Default: `general-purpose` (or `fork` to inherit your context). |
| `model` | No | Override the model: `sonnet`, `opus`, `haiku`, `fable`. Ignored for forks. |
| `effort` | No | Reasoning effort: `low`, `medium`, `high`, `xhigh`, `max`. Only set when the task explicitly demands it. |
| `isolation` | No | `"worktree"` — creates a temporary git worktree so the agent works on an isolated copy of the repo. |

## When to use

**Spawn a subagent when:**

- You have **independent work** to run in parallel (e.g., review two unrelated PRs at once).
- The user asks for a **side quest** that shouldn't block your main thread.
- Answering would mean **reading across many files** — delegate the search to an `Explore` agent and keep the conclusion, not the file dumps.
- You need an **unbiased review** of your own work — give the code to a fresh agent without your assumptions.

**Do the work yourself when:**

- It's a handful of tool calls or a lookup whose target you already know.
- You need to apply a change — only you have the context to edit correctly.

## Prompting patterns

### Pattern 1: Fan-out search

```
Agent: Explore
Prompt: Find all references to "S3 bucket policy" across the project.
         Check .tf files, .md files, and .github/ directory.
```

### Pattern 2: Parallel reviews

```
Agent: general-purpose (or multiple agents, one per file)
Prompt: Review deploy.md for correctness and completeness.
         Read .claude/skills/deploy.md.
         Report any missing steps, unsafe defaults, or unclear sections.
```

### Pattern 3: Fork for long context

```
Agent: fork
Prompt: Continue the Terraform refactoring task.
         The main.tf file has the root module.
         Apply the same patterns to the modules/networking/ directory.
```

### Pattern 4: Architecture plan

```
Agent: Plan
Prompt: Design a Terraform module structure for a multi-account AWS setup.
         The project currently has flat .tf files in each account folder.
         Consider: reusability, state isolation, provider aliases.
         Output a step-by-step migration plan with file paths.
```

## Best practices

1. **Brief the agent like a peer.** State the goal, what you've already ruled out, and which files are relevant. A clear prompt is the only context the agent gets.
2. **Narrow the scope.** An agent that tries to do everything usually does nothing well. Split work into focused, independent tasks.
3. **Don't delegate what you can do inline.** If you can answer in 3 tool calls, just do it — spawning an agent costs more context than it looks.
4. **Don't re-delegate from a fork.** A fork already has your full context — execute directly, don't spawn further agents.
5. **Set isolation for safety.** Use `isolation: "worktree"` when the agent will make edits you don't want mixed with your working tree.

## Worked examples

### Example 1: Research + edit

```
/subagent
  description: Research S3 bucket naming rules
  subagent_type: Explore
  prompt: Find AWS S3 bucket naming rules.
           Check any .md or .tf files for naming conventions already used in this project.
           Summarise the rules and flag any buckets that violate them.
```

### Example 2: Unbiased code review

```
/subagent
  description: Review uncommitted changes
  subagent_type: fork
  prompt: Review the uncommitted changes in this repo for correctness bugs.
           Focus on: Terraform resource names, missing dependencies, and state management.
           Do not assume my intent — flag anything surprising.
```