---
name: causal-trace
description: Trace an action, event, input, or symptom through the relevant code to its observable outcome. Use for debugging crashes, wrong or missing behavior, performance issues, and end-to-end feature or architecture audits.
---

# Causal Trace

Follow the execution, not just a plausible explanation.

1. Locate the real entry point and establish the expected and observed behavior.
2. Follow the relevant execution path to its outcome, across calls, events, callbacks, async tasks, and component boundaries. Track inputs, state changes, outputs, and error paths.
3. At each important transition, check what must be true. Flag broken assumptions, missing work, incorrect state, unnecessary work, or suspicious design.
4. Identify where the behavior first diverges, not merely where the symptom appears. Trace backward from the symptom if useful; explore alternative branches when evidence warrants it.
5. Confirm findings with code references and, when useful and feasible, logs, instrumentation, profiling, or a targeted test. Distinguish observed behavior from static inference and uncertainty.

Keep the investigation proportional. Skip irrelevant internals; expand only where needed. For an audit, continue to the requested endpoint even after finding a defect. Do not invent missing links or claim runtime validation without evidence.

Report the causal path, important findings, evidence, and remaining unknowns concisely. If asked to fix, correct the cause and verify the affected path. Choose your own tools and reporting format.
