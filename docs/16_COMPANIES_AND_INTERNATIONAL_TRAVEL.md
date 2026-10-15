# Independent model-company exhibits and international travel

The eight named companies are fictional, independent simulation businesses. Their architecture, staff identities, schedules, systems and incidents are invented. Public provider locations inspire the city names on compressed island maps; these are not geographic or corporate-campus replicas.

| Company | Simulation city | Country | Exterior |
|---|---|---|---|
| GPT Company | San Francisco | United States | Stepped glass tower |
| Claude Company | San Francisco | United States | Copper courtyard wings |
| DeepSeek Company | Hangzhou | China | Twin towers and elevated bridge |
| Gemini Company | Mountain View | United States | Four-color spire |
| Qwen Company | Hangzhou | China | Terraced purple canopies |
| Mistral Company | Paris | France | Brick and orange roof blocks |
| Llama Company | Menlo Park | United States | Rounded garden tower |
| Grok Company | Memphis | United States | Steel cross-braced tower |

The United States, China and France have separate land masses. Six city communities, three additional residential communities, streets, public office towers, police offices, security offices and fire services surround the companies. The existing six-city coastal region is represented as the fictional Coastal Republic.

Each campus has an automatic sliding entrance, lobby, reception counter, seven employee stations, a separate model research room, synthetic server racks, a meeting area and individual break seats. Reception, research and security terminals open the company controls. Overhead selection lifts the upper building and roof while preserving collision and state. Upper floors are decorative.

## Employees and business workflows

Each company employs a manager, receptionist, support analyst, researcher, model service engineer, security investigator and maintenance technician. All 56 people have unique synthetic names, employer references, responsibilities, individual personalities, colleague relationships, schedules, security profiles and configurable model profiles.

The user selected **offline simulation**. The model-family profiles are labels for the deterministic local goal/memory/policy planner. No GPT, Claude, DeepSeek, Gemini, Qwen, Mistral, Llama or Grok inference API is called, and no local model weights or provider credentials are required. Personality, job, task state and remembered visits shape employee replies. Persistent memories are independent per identity and retain the latest 32 observations. Changing a model profile keeps identity, permissions and memory.

`LocalWorldAdapter` owns `CompanyKernel` and its single authoritative `world.company_state`. Employee movement and building displays consume these records. Structured intents identify the employee, model profile, tool, company scope and memory sources. Tool execution checks employer scope, capabilities and clearance. Social trust and conversation text cannot grant permissions. Model deployments additionally require healthy servers and reviewed security.

The companies process customer-support cases, synthetic model requests/API transactions, research evaluations, internal communications, manager task assignments, business meetings, maintenance, deployments and investigations. Autonomous requests and scoped incident reactions keep businesses active without researcher input. Meetings include three colleagues; individual break schedules use separate seats. All companies share the simulation's office clock rather than real time zones.

Synthetic service incidents degrade the affected company, trigger security and maintenance work, and block deployment. An incident resolves after investigation and server recovery. Company workflows keep their own service state and do not mutate AquaCore or unrelated traditional facilities. AquaCore now has a separate authoritative abstract process/incident engine; see [facility controls and replay](17_AQUACORE_PROCESS_AND_REPLAY.md).

## Controls and transport

- **F / Companies and Travel:** company directory, business requests, employee profiles and transport controls.
- **E:** nearby company employee conversation or reception/research/security terminal.
- **Tab:** overhead/immersive view; select a campus for its cutaway.
- **F5 / F9:** snapshot save/load, including company workflows, memories, profiles, conversations, employee poses and journeys in progress.

To travel, open the Travel tab, choose a country and ship, plane or helicopter, and show its departure point on the map. Walk to the dock or air terminal, reopen the controls and board. The researcher rides an animated vehicle until an authoritative arrival event changes the current country. Pause holds journey progress; snapshot loading resumes the same route and fractional clock position. There are no road bridges between country islands. The routes are compressed charter journeys with automatic flight/sailing; piloting and airline/fleet economics are not modeled.

## Configuration and validation

Edit `config/company_civilization.json` and copy it to `game/data/company_civilization.json`. It defines locations, colors, exterior styles, employee identities, permissions, model profiles and schedules. Validate both copies with `python3 scripts/validate_companies.py` and the existing `validate_config.py`.

Run `bash scripts/launch.sh test-companies` for deterministic business/policy tests, `test-company-scenes` for physical access, employee activity, conversations and transport tests, and `test` for the existing scene/society regressions. `review-companies` creates actual graphical screenshots and short performance samples under `artifacts/city/`. Test logs and exported traces are retained under `artifacts/companies/`.

## Location sources

These sources support public location associations, not the fictional architecture or staffing:

- GPT/OpenAI: [OpenAI services agreement](https://cdn.openai.com/osa/openai-services-agreement.pdf) lists a San Francisco address.
- Claude/Anthropic: [Anthropic privacy policy](https://www.anthropic.com/legal/privacy) lists its San Francisco registered address.
- DeepSeek: [DeepSeek privacy policy](https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html?locale=en_US) names Hangzhou DeepSeek Artificial Intelligence Co., Ltd. in China; the Hangzhou placement is inferred from that public company-name association.
- Gemini/Google: [Google office locations](https://about.google/company-info/locations/) includes Mountain View.
- Qwen/Alibaba: [Alibaba's Qwen page](https://www.alibabagroup.com/en-US/ai-governance/qwen) identifies its developer; [Alibaba media resources](https://home.alibabagroup.com/en-US/resource-video) identify Hangzhou as its global headquarters.
- Mistral: [Mistral privacy policy](https://legal.mistral.ai/terms/privacy-policy/) lists Paris registered offices.
- Llama/Meta: [Meta Open Source privacy policy](https://opensource.fb.com/legal/privacy/) lists Menlo Park.
- Grok/xAI: [City of Memphis](https://memphistn.gov/40formemphis/) documents its local compute-site association. Memphis is a representative simulation location, not a claim about corporate headquarters.

## Independent shared travel (Milestone 19)

Shared operators now have separate bookings and countries with bounded fleet capacity. Only the authenticated owner rides or arrives; viewers inspect the roster and retain read-only domain permissions. Reconnect follows verified journey/arrival state, and version 10 saves preserve independent bookings while accepting older singleton charters. Offline local travel retains the workflow above. See [controls, authority, migration and validation](35_INDEPENDENT_RESEARCHER_TRAVEL.md).
