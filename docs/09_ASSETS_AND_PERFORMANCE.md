# 09 — 3D Asset Pipeline, Styling and Laptop Performance

## Target hardware
Lenovo ThinkPad T14 Gen 5 with Intel Core Ultra 7 165U, integrated Intel graphics, 32 GB installed RAM, 256 GB SSD with ~75 GB free at planning time. This supports a **small optimized 3D research scene**, not a massive photorealistic metropolis or local inference for hundreds of residents.

## Visual language
Start with a coherent stylized industrial smart-city aesthetic: readable silhouettes, restrained material palette, distinctive sector colors/icons, low noise, legible labels. Maintain believable building functions without reproducing detailed sensitive layouts of real critical infrastructure facilities.

## First-slice assets
- Ground plane, sky, roads and sidewalks.
- AquaCore exterior (tanks/basins/office/entrance), NovaMind AI office exterior, City Office exterior.
- Player capsule/low-poly avatar, three resident capsule or low-poly characters.
- Signs/icons to distinguish `traditional`, `hybrid`, `ai_native`.
- Selectable markers, highlights, status indicators, event icons.
- No external paid/large asset packages required.

## Later Blender workflow
1. Create modular `.blend` models with consistent scale (1 Godot unit ≈ 1 meter).
2. Apply transforms; minimize material slots, avoid dense hidden geometry.
3. Export glTF 2.0 binary `.glb` for reproducibility; keep source assets in separate editable asset folder.
4. Import into Godot, inspect normals/collision/animations, set mesh LOD and material compatibility.
5. Asset manifest records origin, license, author, file path, approximate triangles/texture use.

Godot officially recommends glTF 2.0, with `.glb` a supported binary format.

## Rendering strategy
- Use Compatibility/OpenGL renderer first, one directional light plus simple ambient lighting.
- Avoid large shadow-casting light counts, screen-space reflections, real-time global illumination, expensive particles/transparent glass.
- Reuse meshes and materials; `MultiMeshInstance3D` for repeated city props.
- Navigation only around player-relevant region; distant NPCs are simulation-only, not full skeletons/path agents.
- Show interiors as separate small scenes to limit draw cost.
- Use LOD / visibility distance; profile draw calls and scene-tree updates.

## Proposed budgets (targets, validate on device)
- M1: 3 main buildings, 3–6 NPCs, largely built-in meshes, small level; maintain ≥30 FPS at 1280×800 if practical.
- M3: up to 6 main organizations and 10–20 nearby animated NPCs; only a handful of simultaneous model calls, executed on backend.
- Avoid >1–2 GB of downloaded assets in initial repository; track disk use; avoid large local LLM weights until SSD upgraded.
- Render resolution and shadows selectable in options; all physics/collision must remain consistent at low graphical settings.

## Measurements
Capture Godot profiler FPS, frame time and memory usage on the actual laptop at least at initial spawn, dense street, overhead full-district view, and dialogue overlay. Do not claim performance from specs alone.

## Asset/license rule
Use self-created or appropriately licensed assets. Do not lift models from commercial games, proprietary site imagery, or trademarked branding in a way implying company endorsement. Distinguish fictional building representations from official model-provider infrastructure.

## Implemented regional design upgrade

The six-city presentation uses concrete, masonry, glass, metal, road and ground materials from `urban_materials.gd`. A shared seamless grain texture gives surfaces subtle variation. Towers have street entrances, pilasters, stepped upper floors and rooftop plant. Local OT cabinet kits include a door, hinges, handle, ventilation, HMI screen and safety decal. Water and oil sites have pipes and pumps or valves; tanks have rails and transformers have radiator fins. All equipment is fictional presentation geometry.

`WorldVisualBatcher.tscn` combines static geometry by geographic cell, finish and shadow mode. Per-vertex colors retain the source palette, accounting for the active renderer's color space. Original collision and inspection nodes remain intact. Actors, transport, robots, machinery and selection highlights retain their moving meshes. The latest integration run combined 4,644 source meshes into 119 submissions.

Original human assets live in `game/assets/models/people/`. Six styles provide civilian clothing, high-visibility work gear, security uniforms and the researcher. Models have continuous tapered clothing meshes, faces and independent shoulder, elbow, hip and knee pivots. `HumanAvatar` animates nearby walking and carrying poses; a single simpler mesh represents each distant person. Pause and conversation stop resident gait. No third-party model or texture downloads are required.

Regenerate the assets from the project root with the installed Blender executable:

```bash
blender --background --factory-startup --python scripts/asset_pipeline/build_people.py
godot --headless --path game --editor --import --quit
```

If Blender is outside `PATH`, substitute its full path. The script writes twelve GLB files and a manifest containing provenance, triangle counts, file sizes and texture use. It exits immediately after completed exports to avoid the host's background audio cleanup hang. Its source is the editable asset definition.

Run `bash scripts/launch.sh review-design` graphically to capture the upgraded architecture, people, cabinets, plants, stadium, construction and full region. Screenshots and short wall-clock samples are saved under `artifacts/city/`; headless execution cannot verify appearance or rendered performance. Run `MaterialColorReview.tscn` graphically to verify that batched and original material colors match.
