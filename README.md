# raft-kv-store

A small replicated key-value store written in Go. I implemented Raft myself
instead of using a library, to understand how a group of nodes stays consistent
when one of them dies.

It is a learning project, not something to run in production: there is no TLS or
authentication.

## What it does

- `PUT`, `GET` and `DELETE` keys over HTTP
- Elects a leader, and elects a new one if the leader dies
- Replicates every write to a majority before applying it
- Saves its state to disk and recovers after a restart
- Compacts the log with snapshots, and sends a snapshot to a follower that has
  fallen too far behind
- Includes a React dashboard, built into the Go binary

## Try it

You need Go 1.26.9 or newer. Node.js is only needed to build the dashboard.

```bash
make web-build           # optional: without it you get a placeholder page
make cluster-local-up    # 3 nodes on ports 9081-9083
make cluster-local-status
```

Find the leader in the status output. If it is on port 9081:

```bash
curl -X PUT --data-binary 'hello' http://127.0.0.1:9081/v1/kv/greeting
curl http://127.0.0.1:9081/v1/kv/greeting
```

A follower answers `503` and names the leader in the `X-Raft-Leader` header.

`make cluster-smoke` runs the test I care about most: write a key, kill the
leader, and read the key back from the new one.

Stop the cluster with `make cluster-local-down`. The API is documented at
`/docs` on any node.

## How it works

```text
HTTP request -> Raft log -> copied to a majority -> committed -> applied to the map
```

| Folder | Contents |
|---|---|
| `backend/internal/raft` | elections, replication, snapshots, disk storage, RPCs |
| `backend/internal/kv` | the in-memory map and its commands |
| `backend/internal/httpapi` | HTTP handlers and the OpenAPI spec |
| `backend/cmd/kvnode` | wires the pieces into one node |
| `frontend` | the dashboard |

Details that matter for correctness:

- **Election timeouts are random** (300-600 ms, heartbeats every 100 ms), so
  nodes rarely start competing elections at the same moment.
- **A node only votes for a candidate whose log is at least as up to date** as
  its own, so a new leader cannot be missing committed writes.
- **A new leader appends an empty entry.** Raft only commits entries from the
  current term by counting replicas, so without it, older entries could stay
  uncommitted until the next write.
- **Term and vote are written to disk**, so a restarted node does not vote twice
  in the same term.
- **Writes need a majority.** With 3 nodes one can fail; with 2 down, writes stop.

## Known limitations

- Reads come from the leader's memory without confirming it is still the leader,
  so a leader cut off from the others can return stale data.
- A failed disk write is logged, but the node carries on.
- Requests to peers are sent one at a time, so a slow peer delays the rest.
- A follower that is behind is caught up by stepping back one log index per try.
- Cluster membership is fixed at startup.

The first two are what I would fix first.

## Tests

```bash
make check               # format, vet, unit tests, build
make test-integration    # multi-node failure tests
make web-check           # dashboard lint, tests, build
```

I built this with help from an AI coding agent.
