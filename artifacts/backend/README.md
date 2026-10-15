# Milestone 4 evidence

Retained outputs from actual commands:

- `backend_tests.log`: Python/FastAPI backend and provider contract tests.
- `remote_adapter_tests.log`: Godot consumes the actual server-generated `contract_fixture.json`.
- `backend_scene_tests.log`: delayed conversation, ticket, HMI, company and travel confirmation in the full scene tree with controlled transport.
- `regression_world.log`, `regression_companies.log`, `regression_company_scenes.log`, `regression_aquacore.log`, `regression_aquacore_scenes.log`: existing regression suites.
- `configuration_validation.log`: JSON schemas, data copies and retained causal traces.
- `headless_smoke.log` and `editor_import.log`: actual engine run/import output. Editor networking errors reflect blocked debugger sockets; there are no project parse errors.

The fixture is synthetic and contains no provider credentials. Tests use real deterministic kernels; HTTP/WS runs over in-process ASGI transports. Live TCP and actual model weights were not tested. See [launch instructions and limitations](../../docs/19_BACKEND_AND_MODEL_GATEWAY.md).
