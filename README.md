# Spec Dashboard Kaptain Api

JSON Schemas for the documents that pass between the parts of the Kaptain
dashboard: what an agent pushes, what the api is configured with, and what
the api answers a UI.


## The Documents

| Schema                                 | Document                                                              | Written by | Read by |
|----------------------------------------|-----------------------------------------------------------------------|------------|---------|
| `spec-dashboard-kaptain-api-report`    | Everything one agent saw in its environment at one moment             | agent      | api     |
| `spec-dashboard-kaptain-api-config`    | The expected environments, the pipelines they form, and the scoring   | whoever runs the dashboard | api, and a UI's "show pipeline configuration" view |
| `spec-dashboard-kaptain-api-overview`  | The frame around the grid: tabs, environments, priority rules, and of now the span of history | api | UI |
| `spec-dashboard-kaptain-api-history`   | The span of history as it is now: the oldest moment there is data for, and the api's clock | api | UI |
| `spec-dashboard-kaptain-api-grid`      | One tab at one moment: columns, rows, cells and pods, with statuses and priorities | api | UI |
| `spec-dashboard-kaptain-api-changes`   | One tab over a window: each moment something changed, and what it changed from and to | api | UI, and anything else reading history |
| `spec-dashboard-kaptain-api-timeline`  | One tab over a window, for drawing: its pods and its score each time either changed, and its deploys | api | UI |
| `spec-dashboard-kaptain-api-use`       | One pod or one workload over a window: its CPU, memory and disk use as samples, its requests and limits as steps | api | UI |

Each document names the schema version it was written to in its `apiVersion`,
for example `kaptain.org/dashboard-report/1.5`.

Two rules shape them:

- **A report holds facts, not judgements.** The agent says what was declared,
  whether it was found, and its counts, restarts and times. It never says
  healthy or down. The api decides that, so one set of rules judges every
  environment, whatever version its agent is, and the same rules can be
  applied to any past moment.
- **The api derives a grid when asked.** Statuses, what is skipped, what has
  an upgrade waiting, and priorities are all worked out for the moment and
  the priority rule asked for. The rule matters to more than the sort: it
  orders the bands, and so decides which of a cell's statuses is its worst.

Amounts are whole numbers: CPU in millicores, memory and disk in bytes. Times
are RFC 3339, in UTC.


## The Routes

The api serves everything under `/api`. These are not part of the schemas;
they are listed here so the two sides agree.

| Method | Path                                                             | Body or answer | Caller |
|--------|------------------------------------------------------------------|----------------|--------|
| `POST` | `/api/v1/ingest/environments/{environment}/reports`              | report         | agent  |
| `GET`  | `/api/v1/config`                                                 | config         | UI     |
| `GET`  | `/api/v1/overview`                                               | overview       | UI     |
| `GET`  | `/api/v1/history`                                                | history        | UI     |
| `GET`  | `/api/v1/pipelines/{pipeline}/grid`                              | grid           | UI     |
| `GET`  | `/api/v1/environments/{environment}/grid`                        | grid           | UI     |
| `GET`  | `/api/v1/pipelines/{pipeline}/changes`                           | changes        | UI     |
| `GET`  | `/api/v1/environments/{environment}/changes`                     | changes        | UI     |
| `GET`  | `/api/v1/pipelines/{pipeline}/timeline`                          | timeline       | UI     |
| `GET`  | `/api/v1/environments/{environment}/timeline`                    | timeline       | UI     |
| `GET`  | `/api/v1/environments/{environment}/pods/{pod}/use`              | use            | UI     |
| `GET`  | `/api/v1/environments/{environment}/workloads/{kind}/{name}/use` | use            | UI     |

- **`at`**, on overview and grid: the moment to show, as an RFC 3339 time.
  Left out, it is now.
- **An overview says how far history goes only when it is of now.** With
  `at` given, everything in it is of that moment, and `history` is left
  out. History takes no `at`: it is always of now.
- **`from`** and **`to`**, on changes, timeline and use: the window, as RFC
  3339 times. `from` has to be given. `to` left out is now.
- **Changes and timeline can stop short of the window's end.** Such an
  answer has a `next`, and asking again from it carries on. A change at
  exactly `from` is not included. A timeline's first point is at `from`.
- **Use never stops short.** For a wide window the api gathers readings into
  longer spans, and says how long in `periodSeconds`.
- **`strategy`**, on overview, grid, changes and timeline: the id of the
  priority rule. Left out, it is the default.
- **Agents push under `/api/v1/ingest`** so that a gateway can route that
  prefix by itself. A browser sign-in enforced at the gateway cannot apply to
  an agent, which presents a token instead.
- **An agent's token says which environment it is.** It is sent as a bearer
  token. The api holds the SHA-256 of each environment's token, in its
  Secret and not in its config, and compares digests. A report is refused
  unless the token is that environment's and the report names that
  environment.
- **An agent that is not let in is answered 418, whatever was wrong:** an
  environment the dashboard does not expect, one it holds no digest for, no
  token, or the wrong one. The answer says nothing more. The api's log says
  which, and who asked. Once the token is accepted, a report that is refused
  is told why.
- **A grid for one environment** compares it with nothing, so nothing in it
  is skipped or has an upgrade waiting.


## What a Schema Cannot Check

The api checks these in its config when it starts, and refuses to run if one
fails:

- every environment a pipeline names is listed under `environments`
- no two environments share a display name
- no two pipelines share an id, and no two strategies do
- exactly one strategy is the default
- every band a strategy lists is one some status falls in

And these in a report, which it refuses if one fails:

- the environment in the path is the one the report names
- the environment is one the config expects


## Layout

```
src/
  specs/           # The schemas, picked up by the spec build
  examples/        # A full and a minimal example of each document
  test/
    refused/       # One yq expression each, breaking one thing in a full example
.github/
  bin/
    verify-schemas-on-examples.bash   # Hook: examples accepted, broken ones refused
```

Each file in `src/test/refused` is named for the document it breaks and what
it breaks. The build applies it to that document's full example and expects
the schema to refuse the result.


## Usage

Validate a document against a released schema:

```bash
check-jsonschema --schemafile spec-dashboard-kaptain-api-report-1.5.yaml report.yaml
```
