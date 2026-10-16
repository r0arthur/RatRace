#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../game" && pwd)"
if [[ "${1:-play}" == docker ]]; then
    exec bash "$project_dir/../scripts/docker.sh" connect
fi
if [[ "${1:-play}" == lan-acceptance ]]; then
    shift
    acceptance_python="$project_dir/../server/.venv/bin/python"
    if [[ ! -x "$acceptance_python" ]]; then
        echo "Acceptance runner needs backend dependencies. Run bash scripts/backend.sh setup." >&2
        exit 1
    fi
    exec "$acceptance_python" "$project_dir/../scripts/lan_acceptance.py" "$@"
fi
godot_bin=""
for candidate in "${GODOT_BIN:-}" godot godot4 "$HOME/.local/bin/godot"; do
    if command -v "$candidate" >/dev/null 2>&1; then
        godot_bin="$(command -v "$candidate")"
        break
    fi
done
if [[ -z "$godot_bin" ]]; then
    echo "Godot was not found. Install Godot or add it to PATH." >&2
    exit 1
fi

case "${1:-play}" in
    test-acceptance-reports) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/AcceptanceReportTests.tscn ;;
    test-acceptance-report-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/AcceptanceReportSceneTests.tscn ;;
    preview-acceptance-reports) exec "$godot_bin" --path "$project_dir" --scene res://tests/AcceptanceReportPreview.tscn ;;
    test-session-readiness) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/SessionReadinessTests.tscn ;;
    test-session-readiness-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/SessionReadinessSceneTests.tscn ;;
    preview-session-readiness) exec "$godot_bin" --path "$project_dir" --scene res://tests/SessionReadinessPreview.tscn ;;
    lan-client-check) exec python3 "$project_dir/../scripts/lan_session.py" client-check "${2:?Supply your individual client bundle path}" ;;
    test-team-chat) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/TeamChatTests.tscn ;;
    test-team-chat-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/TeamChatSceneTests.tscn ;;
    preview-team-chat) exec "$godot_bin" --path "$project_dir" --scene res://tests/TeamChatPreview.tscn ;;
    test-researcher-travel) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/ResearcherTravelTests.tscn ;;
    test-researcher-travel-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/ResearcherTravelSceneTests.tscn ;;
    preview-researcher-travel) exec "$godot_bin" --path "$project_dir" --scene res://tests/ResearcherTravelPreview.tscn ;;
    test-team-reports) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/TeamReportTests.tscn ;;
    test-team-report-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/TeamReportSceneTests.tscn ;;
    preview-team-reports) exec "$godot_bin" --path "$project_dir" --scene res://tests/TeamReportPreview.tscn ;;
    test-coordination) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/CoordinationTests.tscn ;;
    test-coordination-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/CoordinationSceneTests.tscn ;;
    preview-coordination) exec "$godot_bin" --path "$project_dir" --scene res://tests/CoordinationPreview.tscn ;;
    lan-setup) shift; exec python3 "$project_dir/../scripts/lan_session.py" setup "$@" ;;
    lan-check) exec python3 "$project_dir/../scripts/lan_session.py" check "${2:-$project_dir/../server/.state/lan/host.json}" ;;
    backend-lan) exec python3 "$project_dir/../scripts/lan_session.py" host "${2:-$project_dir/../server/.state/lan/host.json}" ;;
    remote-lan) exec python3 "$project_dir/../scripts/lan_session.py" client "${2:?Supply your individual client bundle path}" ;;
    test-lan) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/LanTests.tscn ;;
    preview-lan) exec "$godot_bin" --path "$project_dir" --scene res://tests/LanPreview.tscn ;;
    shared-setup) exec python3 "$project_dir/../scripts/shared_session.py" setup ;;
    backend-shared) exec python3 "$project_dir/../scripts/shared_session.py" backend ;;
    remote-shared) exec python3 "$project_dir/../scripts/shared_session.py" client "${2:-researcher-sam}" ;;
    test-researchers) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/ResearcherTests.tscn ;;
    test-researcher-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/ResearcherSceneTests.tscn ;;
    preview-researchers) exec "$godot_bin" --path "$project_dir" --scene res://tests/ResearcherPreview.tscn ;;
    test-team) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/TeamTests.tscn ;;
    test-team-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/TeamSceneTests.tscn ;;
    preview-team) exec "$godot_bin" --path "$project_dir" --scene res://tests/TeamPreview.tscn ;;
    play) exec "$godot_bin" --path "$project_dir" ;;
    backend) exec bash "$project_dir/../scripts/backend.sh" run ;;
    backend-workers) AI_CIV_REGION_WORKERS=countries exec bash "$project_dir/../scripts/backend.sh" run ;;
    test-population) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/PopulationTests.tscn ;;
    test-population-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/PopulationSceneTests.tscn ;;
    preview-population) exec "$godot_bin" --path "$project_dir" --scene res://tests/PopulationPreview.tscn ;;
    test-capacity) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/CapacityTests.tscn ;;
    test-capacity-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/CapacitySceneTests.tscn ;;
    preview-capacity) exec "$godot_bin" --path "$project_dir" --scene res://tests/CapacityPreview.tscn ;;
    remote) WORLD_ADAPTER=remote exec "$godot_bin" --path "$project_dir" ;;
    test-backend) exec bash "$project_dir/../scripts/backend.sh" test ;;
    test-remote) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/RemoteAdapterTests.tscn ;;
    test-backend-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/BackendSceneTests.tscn ;;
    test-backend-connection) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/BackendConnectionTests.tscn ;;
    editor) exec "$godot_bin" --editor --path "$project_dir" ;;
    review) exec "$godot_bin" --path "$project_dir" --scene res://tests/CityVisualReview.tscn ;;
    review-cctv) exec "$godot_bin" --path "$project_dir" --scene res://tests/CCTVVisualReview.tscn ;;
    review-automation) exec "$godot_bin" --path "$project_dir" --scene res://tests/AutomationVisualReview.tscn ;;
    review-development) exec "$godot_bin" --path "$project_dir" --scene res://tests/DevelopmentVisualReview.tscn ;;
    review-design) exec "$godot_bin" --path "$project_dir" --scene res://tests/DesignVisualReview.tscn ;;
    review-society) exec "$godot_bin" --path "$project_dir" --scene res://tests/SocietyVisualReview.tscn ;;
    review-interiors) exec "$godot_bin" --path "$project_dir" --scene res://tests/InteriorVisualReview.tscn ;;
    review-companies) exec "$godot_bin" --path "$project_dir" --scene res://tests/CompanyVisualReview.tscn ;;
    review-aquacore) exec "$godot_bin" --path "$project_dir" --scene res://tests/FacilityVisualReview.tscn ;;
    review-research) exec "$godot_bin" --path "$project_dir" --scene res://tests/ResearchVisualReview.tscn ;;
    review-builder) exec "$godot_bin" --path "$project_dir" --scene res://tests/BuilderVisualReview.tscn ;;
    review-sectors) exec "$godot_bin" --path "$project_dir" --scene res://tests/SectorVisualReview.tscn ;;
    test-aquacore) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/FacilityTests.tscn ;;
    test-research) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/ResearchTests.tscn ;;
    test-builder) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/BuilderTests.tscn ;;
    test-sectors) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/SectorTests.tscn ;;
    test-sector-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/SectorSceneTests.tscn ;;
    test-regions) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/RegionalTests.tscn ;;
    test-region-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/RegionalSceneTests.tscn ;;
    test-region-stream) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/RegionalStreamTests.tscn ;;
    test-region-stream-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/RegionalStreamSceneTests.tscn ;;
    test-city-streaming) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/CityStreamingTests.tscn ;;
    benchmark-city-streaming) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/CityStreamingBenchmark.tscn ;;
    review-city-streaming) exec "$godot_bin" --path "$project_dir" --scene res://tests/CityGeometryReview.tscn ;;
    preview-region-stream) exec "$godot_bin" --path "$project_dir" --scene res://tests/RegionalStreamPreview.tscn ;;
    preview-region-workers) exec "$godot_bin" --path "$project_dir" --scene res://tests/RegionWorkerPreview.tscn ;;
    test-region-workers-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/RegionWorkerPreview.tscn ;;
    benchmark-regions) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/RegionalBenchmark.tscn ;;
    preview-regions) exec "$godot_bin" --path "$project_dir" --scene res://tests/RegionalPreview.tscn ;;
    demo-regions) exec "$godot_bin" --path "$project_dir" --scene res://tests/RegionalVisualDemo.tscn ;;
    review-regions) exec "$godot_bin" --path "$project_dir" --scene res://tests/RegionVisualReview.tscn ;;
    benchmark-sectors) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/SectorBenchmark.tscn ;;
    test-builder-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/BuilderSceneTests.tscn ;;
    test-research-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/ResearchSceneTests.tscn ;;
    test-aquacore-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/FacilitySceneTests.tscn ;;
    test-companies) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/CompanyTests.tscn ;;
    test-company-scenes) exec "$godot_bin" --headless --path "$project_dir" --scene res://tests/CompanySceneTests.tscn ;;
    test)
        exec "$godot_bin" --headless --path "$project_dir" -- --integration-test
        ;;
    *) echo "Usage: $0 [play|docker|test-acceptance-reports|test-acceptance-report-scenes|preview-acceptance-reports|lan-acceptance [preflight|run|show|compare]|test-session-readiness|test-session-readiness-scenes|preview-session-readiness|lan-client-check bundle.json|test-team-chat|test-team-chat-scenes|preview-team-chat|test-researcher-travel|test-researcher-travel-scenes|preview-researcher-travel|test-team-reports|test-team-report-scenes|preview-team-reports|test-coordination|test-coordination-scenes|preview-coordination|lan-setup --host IP --allow PEER|lan-check [host.json]|backend-lan [host.json]|remote-lan bundle.json|test-lan|preview-lan|test-team|test-team-scenes|preview-team|shared-setup|backend-shared|remote-shared [researcher-ID]|test-researchers|test-researcher-scenes|preview-researchers|remote|test-capacity|test-capacity-scenes|preview-capacity|test-population|test-population-scenes|preview-population|backend|backend-workers|preview-region-workers|test-region-workers-scenes|editor|test|test-backend|test-remote|test-backend-scenes|test-backend-connection|test-companies|test-company-scenes|test-aquacore|test-aquacore-scenes|test-research|test-research-scenes|test-builder|test-builder-scenes|test-sectors|test-sector-scenes|benchmark-sectors|test-regions|test-region-scenes|test-region-stream|test-region-stream-scenes|test-city-streaming|benchmark-city-streaming|review-city-streaming|preview-region-stream|benchmark-regions|review-regions|preview-regions|demo-regions|review|review-cctv|review-automation|review-development|review-design|review-society|review-interiors|review-companies|review-aquacore|review-research|review-builder|review-sectors]" >&2; exit 2 ;;
esac
