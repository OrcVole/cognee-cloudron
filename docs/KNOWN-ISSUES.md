# Known issues

## With Langfuse tracing on, every health check becomes a trace (v0.1.2 to v0.1.4; FIXED in 0.1.5)

**What it is.** Cloudron polls `healthCheckPath` (`/health`) every 10 seconds. Cognee's `/health` runs
`health_checker.get_health_status()`, whose graph check sends `MATCH () RETURN count(*) LIMIT 1` through the graph
adapter, and the adapter wraps every query in `new_span("cognee.db.graph.query")`. Cognee switches tracing on by
itself when `LANGFUSE_HOST`, `LANGFUSE_PUBLIC_KEY` and `LANGFUSE_SECRET_KEY` are set. So an install wired to Langfuse
sends one root trace per poll: 8,640 a day, measured 2026-11-04 (no other trace name in 24 hours on an idle
install). On the Langfuse side, each trace is stored as several raw-event objects. After about five weeks there were
~494,000, and walking them for the expiry rule cost that Langfuse's MinIO about a third of a core.

**Workaround before 0.1.5.** `COGNEE_TRACING_ENABLED=false` (Cloudron app env) stops it, but it also stops every other
cognee trace.

**Fixed in 0.1.5.** The first option below was taken: nginx answers `location = /health` by proxying to the
backend's root route, which returns a static message without touching a database. Measured on 0.1.4 with tracing
pointed at a local OTLP sink: one `cognee.db.graph.query` span every 10 seconds, matching the platform's poll. On
0.1.5, over 80 seconds (8 platform polls) plus 3 manual polls: none. Other API calls still produced spans, so the
sink was working. The cost: the health check no longer proves the graph store is reachable. If you set
`COGNEE_TRACING_ENABLED=false` only for this, you can remove it after updating.

The two options considered, for the record:

- point `healthCheckPath` at a route that answers without touching a database (nginx `location = /health` proxying
  to the backend's `/`, which returns a static message), accepting that the health check then no longer proves the
  graph DB is reachable; or
- keep the full check but run it outside tracing (needs a small patch to cognee's health router; carry it in
  `docs/FOR-UPSTREAM.md` as an upstream request).

0.1.5 ships the first.
