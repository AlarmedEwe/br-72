# Plano Mestre de Execução & Backlog de Tarefas — *72 Horas* (`BR 72`)

* **Fonte de Verdade:** [GDD.md](./docs/GDD.md) (Vertical Slice / Game Jam Scope — Godot 4.6, GL Compatibility, Jolt Physics)
* **Configuração Atual do Projeto:** [project.godot](./project.godot)
* **Papel Responsável:** Lead Game Designer & Product Owner (PO)
* **Idiomas Alvo (Vertical Slice):** `pt_BR`, `en`, `es` *(com arquitetura pronta para `ja`, `zh_CN`/`zh_TW`, `ru`, `hi`, `ar`)*

---

## 1. Estratégia de Produção, Paralelismo & Divisão Humano vs. Agentes

Este plano foi estruturado para maximizar o **paralelismo entre agentes especializados e independentes**, eliminando gargalos de dependência e conflitos de escrita em arquivos críticos do Godot 4 (como `project.godot`, `.tscn` compartilhadas e `translations.csv`).

### 1.1 Regra da Curadoria Humana (Asset Pipeline)
Tarefas que exigem acesso externo à internet, julgamento estético/licenciamento ou manutenção humana **não são feitas às cegas pelo humano nem automatizadas sem curadoria**:
1. **Etapa 0 (`T0.1` — Agente Scout):** Varre o GDD e produz uma **listagem prévia estruturada** (`docs/ASSETS_MANIFEST.md`) com especificações técnicas (polycount, formato, licença, caminho exato no projeto e termos de busca).
2. **Etapa 1 (`T1.H1` / `T1.H2` — Executor Humano / PO):** Recebe a listagem do Agente Scout, baixa, faz a curadoria e deposita os arquivos finais nas pastas de destino.
3. **Desbloqueio Assíncrono:** As **Etapas 2 e 3 NÃO esperam pela curadoria humana**. Todos os agentes de código, simulação, level design e UI trabalham imediatamente em paralelo usando **greyboxes 3D** (`BoxMesh`/`CylinderMesh`), **placeholders visuais** e **sinais de áudio sintéticos/silenciosos**. A troca pelos assets reais ocorre somente na **Etapa 4**, também em paralelo.

### 1.2 Fluxo de Ondas (Waves) e Dependências

```mermaid
flowchart LR
    subgraph E0["ETAPA 0: Contratos & Briefing (Paralela)"]
        T01["T0.1 Agente Scout\nLista de Assets"]
        T02["T0.2 Agente Arquitetura\nContratos, Pastas & project.godot"]
    end

    subgraph E1["ETAPA 1: Curadoria Humana (Assíncrona)"]
        TH1["T1.H1 Humano/PO\nDownload & Curadoria 3D/2D/Áudio"]
        TH2["T1.H2 Humano/PO\nDownload & Validação de Fontes"]
    end

    subgraph E2["ETAPA 2: Core & Sistemas (6 Trilhas Paralelas)"]
        T2A["2A: Tempo & Eventos"]
        T2B["2B: Logística D0 & Lojas"]
        T2C["2C: Vitais & Estresse"]
        T2D["2D: Utilidades Domésticas"]
        T2E["2E: i18n CSV & Tema"]
        T2F["2F: AudioManager & Shaders"]
    end

    subgraph E3["ETAPA 3: Cenas Isoladas & UI (3 Trilhas Paralelas)"]
        T3A["3A: Player, Inventário & Interativos"]
        T3B["3B: Casa Greybox, Câmera 640x360 & NavMesh"]
        T3C["3C: HUD, Menu Carro & Telas UI (Hi-DPI)"]
    end

    subgraph E4["ETAPA 4: Asset Pass (5 Trilhas Paralelas)"]
        T41A["4.1a Cenário 3D Final"]
        T41B["4.1b Props & Player 3D Final"]
        T42["4.2 Fontes Multi-Escrita"]
        T43["4.3 Ícones 2D & Texturas"]
        T44["4.4 Áudio Real & Legendas"]
    end

    subgraph E5["ETAPA 5: Integração & QA (Agentes)"]
        T51["T5.1 Integração Main.tscn"]
        T52["T5.2 Testes Headless & Auditoria i18n"]
        T53["T5.3 Simulação Balanceamento 72h"]
    end

    T01 --> TH1
    T01 --> TH2
    T02 --> E2
    T02 --> E3

    E2 --> E4
    E3 --> E4
    TH1 --> T41A & T41B & T43 & T44
    TH2 --> T42

    E4 --> T51
    T51 --> T52
    T51 --> T53
```

---

## 2. Catálogo de Executores & Fronteiras de Escrita (Anti-Conflito)

> **Regra de Ouro Godot 4:** Dois agentes executando em paralelo **nunca** podem editar o mesmo arquivo `.tscn`, `.tres` ou `project.godot`. Cada executor possui um escopo exclusivo de escrita.

| Código do Executor | Perfil / Especialidade | Escopo Exclusivo de Escrita | O que é PROIBIDO tocar fora da sua etapa |
| :--- | :--- | :--- | :--- |
| **`HUMANO-PO`** | Curador Humano / Product Owner | `res://assets/incoming/**` e pastas finais de `res://assets/**` | Scripts `.gd`, cenas `.tscn`, `project.godot` |
| **`AGENTE-SCOUT`** | Technical Artist & Asset Researcher | `docs/ASSETS_MANIFEST.md` | Qualquer arquivo de código ou cena |
| **`AGENTE-ARQUITETURA`** | Principal Godot Engineer | `project.godot`, `docs/CONTRACTS.md`, `scripts/resources/*.gd`, `scenes/Main.tscn` (Etapa 5) | Implementação interna de gameplay/UI/lógica de lojas |
| **`AGENTE-TEMPO-EVENTOS`** | Systems Engineer (Clock & Timeline) | `scripts/autoloads/time_manager.gd`, `scripts/autoloads/event_manager.gd`, `scripts/autoloads/game_manager.gd` | `project.godot`, cenas UI, cenas 3D |
| **`AGENTE-LOGISTICA-D0`** | Economy & Data Designer | `resources/items/*.tres`, `resources/stores/*.tres`, `scripts/autoloads/shopping_manager.gd`, `scripts/resources/car_cargo.gd` | UI do carro (`CarExpeditionMenu.tscn`), cenas 3D |
| **`AGENTE-SOBREVIVENCIA`** | Gameplay Systems (Vitals & Sanity) | `scripts/systems/survival_vitals.gd`, `scripts/systems/stress_modifiers.gd` | Shaders, UI, cena do jogador |
| **`AGENTE-UTILIDADES`** | Domestic Simulation Engineer | `scripts/systems/{water,fridge,gas_stove,comms,house_hazard,lighting_battery}_system.gd` | Meshes 3D ou menus UI |
| **`AGENTE-3D-GAMEPLAY`** | 3D Interaction & Player Engineer | `scenes/player/**`, `scripts/player/**`, `scenes/interactables/**`, `scripts/interactables/**` | `HouseWorld.tscn`, `UILayer` |
| **`AGENTE-LEVEL-DESIGN`** | 3D Environment & Lighting Artist | `scenes/world/**`, `scripts/world/**` | Scripts de `interactables/**` e `UILayer` |
| **`AGENTE-UI-DIEGETICA`** | UI/UX & Godot Control Engineer | `scripts/autoloads/ui_manager.gd`, `ui/**`, `scripts/ui/**` (exceto `ui/themes/**` e `DiegeticDocumentViewer`) | `World3D`, lógica de compra ou simulação |
| **`AGENTE-I18N`** | Localization & Typography Specialist | `localization/**`, `scripts/autoloads/localization_manager.gd`, `ui/themes/**`, `ui/components/DiegeticDocumentViewer.tscn` | Textos hardcoded ou cenas de gameplay |
| **`AGENTE-AUDIO-VFX`** | Audio Programmer & Shader Artist | `scripts/autoloads/audio_manager.gd`, `resources/audio/**`, `shaders/**`, `scenes/vfx/**`, `scripts/vfx/**` | Lógica de UI ou física 3D |
| **`AGENTE-QA`** | QA Automation & Game Balance | `tests/**`, `docs/QA_REPORT.md` | Alterações diretas de produção sem abrir bugfix explícito |

---

## 3. Backlog Detalhado por Etapa

### Legenda de Prioridade (MoSCoW)
* **`[MUST]`** — Obrigatório para o Vertical Slice jogável.
* **`[SHOULD]`** — Alto valor de imersão/arquitetura; entra no Vertical Slice salvo risco crítico de prazo.
* **`[COULD]`** — Polimento atmosférico de baixo acoplamento.

---

### ETAPA 0 — Contratos Arquiteturais & Briefing de Curadoria
*Objetivo: Criar o mapa de compras de assets para o humano e travar todas as assinaturas de código/pastas para que as Etapas 2 e 3 rodem em paralelo sem retrabalho.*

- [ ] **T0.1** `[MUST]` `[AGENTE-SCOUT]` **Gerar Manifesto Completo e Lista de Curadoria de Assets**
  * **Dependências:** Nenhuma *(inicia em paralelo com `T0.2`)*.
  * **Escopo de Escrita:** `docs/ASSETS_MANIFEST.md`
  * **Descrição:** Mapear todos os assets necessários pelo GDD com orçamento técnico para `GL Compatibility` + `640x360 Nearest`, formatos recomendados (`.glb`, `.ogg`/`.wav`, `.png`, `.ttf`/`.otf`), licenças aceitas (`CC0`, `CC-BY`, `OFL`), termos de pesquisa sugeridos (Kenney, Quaternius, Poly Pizza, Freesound, Google Fonts) e pasta exata de destino:
    * **3D Casa & Mobília Interior Paulista:** Paredes/piso, garagem, carro popular (porta-malas separável), filtro de barro paulista, botijão P13, fogão 4 bocas, geladeira, garrafão 20L, balde 15L, caixa de mantimentos, rádio a pilha, vela, sofá, cama, pia/torneira, janelas/portas, telha/goteira, lona preta, varanda + lago + portão.
    * **2D / UI:** Ícones de todos os itens dos 5 comércios, ícones dos 5 vitais, textura prancheta/painel automotivo.
    * **Fontes Multi-Alfabeto:** Fonte primária estilizada (Latim) + fallbacks obrigatórios (`Noto Sans` Cirílico, `Noto Sans Devanagari`, `Noto Sans CJK JP/SC`, `Noto Sans Arabic`).
    * **Áudio / SFX / Rádio:** Alarme SMS Defesa Civil, sirenes distantes, ronco/rodagem do carro na expedição, chuva fraca/torrencial, rajadas de vento, trovões, estática de rádio, 3-4 vinhetas faladas/simuladas em PT-BR atmosférico + faixa musical suave, batidas na porta da varanda, fogo do fogão/fósforo, água enchendo/filtrando, porta da geladeira, passos em piso frio/madeira.
  * **DoD (Aceite):** `docs/ASSETS_MANIFEST.md` publicado com tabela checklist, colunas de Status/Licença/Caminho Destino e instruções simples para entrega ao Humano.

- [ ] **T0.2** `[MUST]` `[AGENTE-ARQUITETURA]` **Bootstrap do Projeto Godot 4.6, Esquemas de `Resource` & Contratos de Sinais**
  * **Dependências:** Nenhuma *(inicia em paralelo com `T0.1`)*.
  * **Escopo de Escrita:** `project.godot`, `docs/CONTRACTS.md`, `scripts/resources/{item_data,store_data,store_item,car_cargo,container_data}.gd`, `scripts/autoloads/{game_manager,time_manager,shopping_manager,event_manager,localization_manager,ui_manager,audio_manager}.gd` (stubs com assinaturas e sinais completos).
  * **Descrição:**
    * Criar estrutura de diretórios padrão (`res://scripts/`, `res://resources/`, `res://scenes/`, `res://ui/`, `res://assets/`, `res://localization/`, `res://shaders/`, `res://tests/`).
    * Implementar os 5 `Resource` exatos da Seção 8.2 do GDD garantindo que textos armazenem apenas chaves `i18n` resolvidas via `tr()`:
      * `ItemData`: incluindo `is_perishable`, `is_dry_food`, `temp_restore`, `fatigue_restore` e `special_tag` (`"CURES_INJURY"`, `"REPAIRS_GAS_REGULATOR"`, `"PURIFIES_WATER"`, `"SEALS_LEAK"`).
      * `StoreData` (com `open_minute`, `close_minute` e `is_open_at(hour, minute)` para suportar `08:30` e `16:30`), `StoreItem` e `CarCargo`.
      * `ContainerData`: com `enum LiquidType { EMPTY, CLEAN_WATER, DIRTY_WATER, BOILED_WATER }`, `capacity_liters`, `current_liters`, `is_heavy`, `is_full()` e `is_potable()`.
    * Criar stubs com **contratos de sinais e métodos públicos** dos 7 Autoloads e registrá-los uma única vez em `project.godot`.
    * Validar/configurar `project.godot`: InputMap (`move_interact`, `cancel_close`, `pause_status`), camadas de física Jolt (Player, World, Interactable), e garantir que `TextServerAdvanced` (ICU + HarfBuzz) permaneça ativo.
    * Documentar todos os contratos de sinais, assinaturas e convenção de prefixos de chaves `i18n` (`UI_*`, `ITEM_*`, `STORE_*`, `DIALOG_*`, `RADIO_*`, `EVENT_*`, `GAMEOVER_*`) em `docs/CONTRACTS.md` para permitir que UI e localização trabalhem em paralelo.
  * **DoD (Aceite):** Projeto abre/valida em `godot --headless --quit` sem erros de parse; todos os Autoloads e `Resource` existem com docstrings e contratos congelados.

---

### ETAPA 1 — Curadoria Humana de Assets *(Fluxo Paralelo Assíncrono)*
*Objetivo: O Humano/PO recebe a lista do Agente Scout, baixa e seleciona os assets externos com coerência visual e licença limpa. **Esta etapa roda em paralelo às Etapas 2 e 3** sem bloquear código nem greyboxing.*

- [ ] **T1.H1** `[MUST]` `[HUMANO-PO]` **Curadoria, Download e Triagem de Assets 3D, Ícones 2D e Áudio**
  * **Dependências:** `T0.1`. *(Não bloqueia Etapas 2 e 3; bloqueia apenas `T4.1a`, `T4.1b`, `T4.3` e `T4.4`)*
  * **Escopo de Escrita:** `res://assets/models/**`, `res://assets/icons/**`, `res://assets/audio/**` + atualização de status/licenças em `docs/ASSETS_MANIFEST.md`.
  * **Descrição:**
    * Revisar a lista fornecida em `docs/ASSETS_MANIFEST.md`.
    * Pesquisar/baixar os modelos low-poly, ícones e SFX/ambiências da internet validando licença livre/comercial e consistência estética (Brasil interiorano / low-poly lo-fi).
    * Renomear e depositar nos caminhos exatos especificados no manifesto, marcando `[OK]` ou anotando substituições necessárias.
  * **DoD (Aceite):** Todos os itens `[MUST]` do manifesto presentes nas pastas alvo em formatos suportados pelo Godot 4.6 (`.glb`, `.png`, `.ogg`/`.wav`) com licença registrada.

- [ ] **T1.H2** `[SHOULD]` `[HUMANO-PO]` **Download e Curadoria da Cadeia de Fontes Multi-Alfabeto**
  * **Dependências:** `T0.1`. *(Bloqueia apenas `T4.2`)*
  * **Escopo de Escrita:** `res://assets/fonts/**`
  * **Descrição:** Baixar da lista do `ASSETS_MANIFEST.md` a fonte primária legível/estilizada para Latim (`pt_BR`, `en`, `es`) e os pacotes oficiais `Noto Sans` (Cirílico, Devanagari com tabelas `GSUB`/`GPOS`, CJK JP/SC ou `DotGothic16`, e `Noto Sans Arabic`).
  * **DoD (Aceite):** Arquivos `.ttf`/`.otf` depositados em `res://assets/fonts/` conforme nomenclatura do manifesto.

---

### ETAPA 2 — Núcleo Sistêmico, Lógica de Simulação & Dados
*Objetivo: Implementar toda a espinha dorsal lógica do jogo em 6 trilhas simultâneas após `T0.2`, usando apenas contratos tipados e sinais (zero dependência de assets finais).*

#### Trilha 2A — Tempo, Cronograma & Máquina de Estados (`AGENTE-TEMPO-EVENTOS`)
- [ ] **T2A.1** `[MUST]` `[AGENTE-TEMPO-EVENTOS]` **Implementar `TimeManager.gd` (Escala D0 + 72h + Acelerações)**
  * **Dependências:** `T0.2`. *(Paralela a todas as trilhas 2B–2F e 3A–3C)*
  * **Escopo de Escrita:** `scripts/autoloads/time_manager.gd`
  * **Descrição:** Implementar simulação contínua conforme Seções 2.1 e 10.1 do GDD: `REAL_SECONDS_PER_GAME_HOUR = 25.0`, início D0 `07:00` (`D0_START_HOUR = 7`), gatilho da crise D1 `01:00` (`CRISIS_TRIGGER_HOUR = 25`), vitória D4 `01:00` (`TOTAL_GAME_HOURS = 97`). Suportar multiplicadores `1.0x` (ativo), `4.0x` (sofá), `8.0x` (cama), débito instantâneo (`advance_minutes_instant`), emissão garantida do sinal `hour_passed` via loop `while last_emitted_hour < total_hours` (inclusive em saltos rápidos), `day_phase_changed`, `crisis_started`, e formatação localizada `UI_CLOCK_D0` / `UI_CLOCK_ISOLATION` sem concatenação.
  * **DoD (Aceite):** Relógio avança 1h in-game a cada 25s em `1.0x`; emite `hour_passed` a cada hora cruzada; dispara `crisis_started` exatamente em D1 01:00 e vitória em D4 01:00.

- [ ] **T2A.2** `[MUST]` `[AGENTE-TEMPO-EVENTOS]` **Implementar `EventManager.gd` (18 Eventos Cronológicos) & `GameManager.gd`**
  * **Dependências:** `T0.2`. *(Pode rodar em paralelo ou sequência imediata com `T2A.1` dentro da trilha)*
  * **Escopo de Escrita:** `scripts/autoloads/event_manager.gd`, `scripts/autoloads/game_manager.gd`
  * **Descrição:**
    * Em `GameManager`: máquina de estados (`PHASE_D0_SHOPPING`, `PHASE_72H_SURVIVAL`, `GAME_OVER`, `VICTORY_DEMO`), pausa global, registro de causa de Game Over (chave i18n) e reset limpo de sessão.
    * Em `EventManager`: tabela horária completa da Seção 7 do GDD (18 marcos: D0 07:00 Despertar/SMS, 08:00 Comércio Local, 08:30 Disk-Gás, 16:30 Fecha Ferragens, 17:00 Fecha Disk-Gás, 19:00 Fecha Mercadinho, 20:00 Fecha Drogaria, 21:00 Encerramento Geral / Fecha Atacadão, D1 01:00 Bloqueio Total, D1 10:00 Queda Luz, D1 14:00 Corte Água, D1 22:00 Vendaval, D2 08:00 Chuva Ácida/Torrencial, D2 16:00 Rádio Truncado, D2 23:00 Transbordamento Lago, D3 07:00 Vultos/Batidas Varanda, D3 18:00 Goteira Sala, D4 01:00 Fim 72h). Garantir disparo único mesmo após saltos rápidos (`advance_minutes_instant` no D0 ou dormir `8.0x`).
  * **DoD (Aceite):** Todos os 18 eventos disparam no horário exato ou imediatamente após salto temporal que ultrapasse seu marco, sem pular nem duplicar eventos.

#### Trilha 2B — Economia, Lojas & Logística do Dia 0 (`AGENTE-LOGISTICA-D0`)
- [ ] **T2B.1** `[MUST]` `[AGENTE-LOGISTICA-D0]` **Criar Catálogo `.tres` de Itens e dos 5 Estabelecimentos Paulistas**
  * **Dependências:** `T0.2`. *(Paralela a todas as trilhas)*
  * **Escopo de Escrita:** `resources/items/*.tres`, `resources/stores/*.tres`
  * **Descrição:** Criar recursos `ItemData` (preenchendo `is_perishable`, `is_dry_food`, `temp_restore`, `fatigue_restore`, `special_tag`) e `StoreData`/`StoreItem` (com `open_minute`/`close_minute`) para os 5 comércios (Seção 3.2 do GDD):
    1. *Mercadinho do Bairro (Seu Geraldo)* (`08:00–19:00`, viagem `40m`, `+20%` preço, fila `5–10m`): mantimentos avulsos, bolachas (`is_dry_food = true`), café (`temp_restore`, `stress_relief`), fósforos, pilhas AA.
    2. *Atacadão Regional (Rodovia)* (`07:00–21:00`, viagem `120m`, `-30%` preço, fila `20–30m`): fardo água 6x1.5L, arroz 5kg, feijão 5kg, fardo velas, enlatados/perecíveis.
    3. *Disk-Gás & Galões Valdomiro* (`08:30–17:00`, viagem `60m`, tabelado, fila `15–20m`): Botijão P13 reserva (`28kg`), Garrafão 20L (`21kg`), mangueira e regulador de gás reserva (`special_tag = "REPAIRS_GAS_REGULATOR"`).
    4. *Drogaria São Pedro* (`08:00–20:00`, viagem `70m`, padrão, fila `10–15m`): pastilhas de cloro (`special_tag = "PURIFIES_WATER"`), calmantes (`-40%` estresse), curativos (`special_tag = "CURES_INJURY"`).
    5. *Casa do Campo (Ferragens)* (`08:00–16:30`, viagem `80m`, técnica, fila `10m`): balde plástico 15L, lona preta reforçada (`special_tag = "SEALS_LEAK"`), fita isolante, lanterna tática.
    * *Regra:* Todos os nomes/descrições usam apenas `name_key`/`desc_key` i18n. Ícones ficam `null` ou apontando para textura placeholder até `T4.3`.
  * **DoD (Aceite):** Todos os `.tres` carregam sem erro; pesos, preços, filas, horários com minutos (`08:30`, `16:30`) e tags mecânicas batem 100% com o GDD.

- [ ] **T2B.2** `[MUST]` `[AGENTE-LOGISTICA-D0]` **Implementar `ShoppingManager.gd` & Lógica de Porta-Malas (`CarCargo.gd`)**
  * **Dependências:** `T0.2`, `T2B.1`.
  * **Escopo de Escrita:** `scripts/autoloads/shopping_manager.gd`, `scripts/resources/car_cargo.gd`
  * **Descrição:** Implementar saldo inicial `R$ 650,00`, validação de abertura da loja pela hora atual do `TimeManager`, cálculo de tempo de expedição (`Viagem + Soma(search_and_queue_time)`), limite rígido do porta-malas (`100.0 kg`), débito financeiro + avanço temporal na confirmação da viagem, geração dos itens no inventário do porta-malas para retirada física, e bloqueio total das expedições após `crisis_started` (D1 01:00).
  * **DoD (Aceite):** Compra acima de `R$ 650,00`, acima de `100 kg`, fora do horário ou pós-01:00 é bloqueada com chave de erro localizada; confirmação debita tempo e dinheiro corretamente.

#### Trilha 2C — Sobrevivência, Status Vitais & Sanidade (`AGENTE-SOBREVIVENCIA`)
- [ ] **T2C.1** `[MUST]` `[AGENTE-SOBREVIVENCIA]` **Implementar `SurvivalVitals.gd` (Sede, Fome, Temp, Fadiga, Estresse & Ferimento)**
  * **Dependências:** `T0.2`. *(Paralela a todas as trilhas)*
  * **Escopo de Escrita:** `scripts/systems/survival_vitals.gd`
  * **Descrição:** Modelar os 5 atributos (`0.0` a `100.0`) e estado condicional de ferimento com as taxas da Seção 4 do GDD:
    * **Sede** (`100%`, `-10%/6h`, agravante comida com `ItemData.is_dry_food`; `<15%` sinaliza visão borrada e `-30%` velocidade; `0%` por `3h` in-game → Game Over).
    * **Fome** (`100%`, `-10%/12h`, agravante carregar itens pesados; `<20%` dobra ganho de estresse e bloqueia sprint; `0%` → dano vital / Game Over).
    * **Temperatura** (`100%`, roupa molhada `-5%/min` e frio da madrugada; restaurável via `ItemData.temp_restore`, ex: café quente; `<30%` tremor de tela; `<10%` Hipotermia Game Over).
    * **Fadiga** (`100%`, `-10%/4h`, agravante `>18h` sem dormir; restaurável por descanso/sono ou `ItemData.fatigue_restore`; `<15%` dispara micro-apagões de `2s`).
    * **Estresse/Pânico** (`0%`, `+2%/h` no escuro base; `>80%` dispara alucinações/aberração cromática; `100%` por `1h` → Surto Psicótico Game Over).
    * **Ferimento Leve (`is_injured`):** `-15%` velocidade e `+4%/h` estresse por dor até usar `Curativos` (`special_tag == "CURES_INJURY"`).
  * **DoD (Aceite):** Todas as taxas de decaimento reagem ao tempo virtual (`TimeManager`), incluindo durante acelerações `4x`/`8x` e debits do D0 de forma coerente.

- [ ] **T2C.2** `[SHOULD]` `[AGENTE-SOBREVIVENCIA]` **Implementar `StressModifiers.gd` (Fontes de Pânico & Alívio)**
  * **Dependências:** `T2C.1`.
  * **Escopo de Escrita:** `scripts/systems/stress_modifiers.gd`
  * **Descrição:** Integrar fontes dinâmicas da Seção 4.1 consultando `LightingAndBatterySystem.is_room_lit(room_id)`:
    * `+`: cômodo totalmente escuro (`+5%/h`), vazamento de gás no regulador (`+3%/h`), rádio com óbitos/estática (`+10%`), vendaval em janela destrancada (`+8%`), vultos na varanda (`+15%`), batidas D3 07:00 (`+20%`).
    * `-`: vela acesa ou lanterna no cômodo (`-4%/h`), café/chá quente (`-25%`), calmante (`-40%`), rádio musical (`-5%/h`), leitura do Álbum de Família/Livro (`-15%` após `10s`), aplicação de curativo (`-5%` conforto), trancar portas/janelas.
  * **DoD (Aceite):** Cada modificador aplica o delta exato e emite sinais para feedback de UI/Áudio/VFX.

#### Trilha 2D — Utilidades Domésticas & Simulação Tátil (`AGENTE-UTILIDADES`)
*Nota de Paralelismo: As 4 tarefas abaixo operam em arquivos separados e podem ser executadas por 1 agente sequencialmente ou por até 4 instâncias paralelas de `AGENTE-UTILIDADES`.*

- [ ] **T2D.1** `[MUST]` `[AGENTE-UTILIDADES]` **Implementar Sistema Hídrico Doméstico (`water_system.gd`)**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `scripts/systems/water_system.gd`
  * **Descrição:** Simular o fluxo da Seção 5.1 utilizando `ContainerData` (`EMPTY`, `CLEAN_WATER`, `DIRTY_WATER`, `BOILED_WATER`): Rede Pública (corta D1 14:00) → `Caixa d'Água 500L` (`50 unidades`) → Torneiras Cozinha/Banheiro → Balde `15L` / Garrafão `20L` → `Filtro de Barro` (recebe até `8L` de `DIRTY_WATER` da chuva, filtra `1L` a cada `15s` reais para `CLEAN_WATER`). Incluir purificação via pastilhas de cloro (`PURIFIES_WATER`) e penalidade de náusea/vômito/perda severa de hidratação ao beber `DIRTY_WATER`.
  * **DoD (Aceite):** Torneiras puxam da caixa após D1 14:00 até zerar; filtro converte exatamente 1L/15s reais mesmo quando não está sendo observado diretamente.

- [ ] **T2D.2** `[SHOULD]` `[AGENTE-UTILIDADES]` **Implementar Geladeira Térmica, Fogão P13 (c/ Regulador) & Rádio/Celular**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `scripts/systems/fridge_system.gd`, `scripts/systems/gas_stove_system.gd`, `scripts/systems/comms_system.gd`
  * **Descrição:**
    * `fridge_system.gd`: Queda da rede D1 10:00 inicia decaimento de `Frio Residual` (`100%` → `-1%/h` fechada; `-8%` instantâneo por abertura de porta; itens com `ItemData.is_perishable == true` estragam rápido `<20%`).
    * `gas_stove_system.gd`: Requer fósforo para acender; mede carga do botijão P13, aceita troca pelo botijão reserva e trata **vazamento no regulador** (risco na troca/uso que trava ignição segura e gera cheiro de gás até usar **Mangueira e Regulador Reserva** com `special_tag == "REPAIRS_GAS_REGULATOR"`). Suporta 3 receitas (Ferver `DIRTY_WATER` → `BOILED_WATER`, Café quente, Refeição completa arroz+feijão+água → 3 porções `+50%` fome).
    * `comms_system.gd`: Celular (sem sinal no D1, bateria zera na H18) e Rádio a Pilha (consome **Pilhas AA**, estações Defesa Civil / Musical, transmissões inconsistentes pós-H36).
  * **DoD (Aceite):** Penalidade de `-8%` por abertura de geladeira, troca de botijão/regulador, receitas e corte do celular/rádio validados por sinais.

- [ ] **T2D.3** `[SHOULD]` `[AGENTE-UTILIDADES]` **Implementar Manutenção da Casa: Janelas, Vendaval, Goteira & Riscos (`house_hazard_system.gd`)**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `scripts/systems/house_hazard_system.gd`
  * **Descrição:** Controlar estado trancado/destrancado de janelas e portas (vendaval D1 22:00 notifica `LightingAndBatterySystem` para apagar velas em cômodos com janela destrancada e gera `+8%` estresse), risco de **Ferimento Leve** (`is_injured`) ao executar reparos no breu/fadiga crítica ou por vidro no vendaval, e evento de Goteira Severa na Sala (D3 18:00), exigindo posicionar balde (`ContainerData`) embaixo ou vedar com lona preta (`SEALS_LEAK` + fita isolante).
  * **DoD (Aceite):** Goteira não mitigada degrada conforto/alaga zona; balde captura `DIRTY_WATER` utilizável no filtro.

- [ ] **T2D.4** `[MUST]` `[AGENTE-UTILIDADES]` **Implementar Sistema de Iluminação Doméstica, Velas & Lanterna (`lighting_battery_system.gd`)**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `scripts/systems/lighting_battery_system.gd`
  * **Descrição:** Gerenciar a iluminação por cômodo (`room_id`): rede elétrica ativa antes de D1 10:00, **velas acesas** por cômodo (consomem fósforo ao acender, duram **4h in-game** por unidade, apagam no vendaval se janela do cômodo estiver destrancada) e **Lanterna Tática** (liga/desliga no cômodo atual do jogador, consome bateria `0–100%` recarregável com **Pilhas AA** do bolso). Expor `is_room_lit(room_id: String) -> bool` e emitir `room_lighting_changed`, `candle_extinguished` e `flashlight_battery_changed`.
  * **DoD (Aceite):** `is_room_lit()` reflete em tempo real rede elétrica, velas queimando (4h) e lanterna ativa; `StressModifiers` e `WorldLightingController` consomem o estado sem lógica duplicada.

#### Trilha 2E — Arquitetura de Localização (i18n) & Tema Multi-Alfabeto (`AGENTE-I18N`)
- [ ] **T2E.1** `[MUST]` `[AGENTE-I18N]` **Criar `translations.csv` Mestre (`pt_BR`, `en`, `es`) & `LocalizationManager.gd`**
  * **Dependências:** `T0.2`. *(Paralela a todas as trilhas)*
  * **Escopo de Escrita:** `localization/translations.csv`, `scripts/autoloads/localization_manager.gd`
  * **Descrição:**
    * Popular `translations.csv` com colunas `keys,pt_BR,en,es` (e colunas reservadas ou estrutura limpa para `.po` futuro de plurais eslavos) cobrindo UI, relógio (`UI_CLOCK_D0`, `UI_CLOCK_ISOLATION`), moeda (`UI_CURRENCY_BRL`), todas as 5 lojas, todos os itens, diálogos, falas/legendas do rádio, SMS da Defesa Civil e telas de Game Over / Vitória.
    * Proibição absoluta de concatenação: todos os textos compostos usam placeholders nomeados (`.format({"day": ..., "hour": ...})`).
    * Implementar `LocalizationManager.gd` com `set_locale()`, `format_currency()` (respeitando `,` vs `.` conforme Seção 10.3) e formatação de unidades métricas.
  * **DoD (Aceite):** `translations.csv` válido (RFC 4180 UTF-8 sem BOM quebrado), zero chaves ausentes entre `pt_BR`, `en` e `es`.

- [ ] **T2E.2** `[SHOULD]` `[AGENTE-I18N]` **Configurar `Theme` Global Elástico & `DiegeticDocumentViewer` (CJK / Devanagari / RTL)**
  * **Dependências:** `T0.2`, `T2E.1`.
  * **Escopo de Escrita:** `ui/themes/main_theme.tres`, `ui/components/DiegeticDocumentViewer.tscn`, `scripts/ui/diegetic_document_viewer.gd`
  * **Descrição:**
    * Configurar `main_theme.tres` com `line_spacing` e paddings `+35%` a `+40%` (evitando *clipping* de *matras* Devanagari e diacríticos) e estilos preparados para expansão horizontal `+35%`. (Usará fontes de sistema/fallback temporárias até `T4.2`).
    * Criar componente isolado `DiegeticDocumentViewer` (para avisos da Defesa Civil / notas) capaz de alternar para orientação vertical (`TextServer.DIRECTION_TTB`) conforme Seção 9.4.
  * **DoD (Aceite):** `Theme` e `DiegeticDocumentViewer` testados com strings longas em Russo, Japonês, Hindi e Árabe simulados sem corte de linha.

#### Trilha 2F — Áudio Core & Shaders de Sobrevivência (`AGENTE-AUDIO-VFX`)
- [ ] **T2F.1** `[MUST]` `[AGENTE-AUDIO-VFX]` **Implementar `AudioManager.gd` & Estrutura de Buses (com Placeholders)**
  * **Dependências:** `T0.2`. *(Paralela a todas as trilhas)*
  * **Escopo de Escrita:** `scripts/autoloads/audio_manager.gd`, `resources/audio/audio_bus_layout.tres`
  * **Descrição:** Configurar buses (`Master`, `Ambience`, `SFX`, `Radio`, `UI`), crossfade atmosférico de chuva/vento conforme intensidade dos eventos, canal de rádio com filtro passa-banda/estática e emissão de legendas traduzidas via `tr(subtitle_key)` sempre que falas/avisos da Defesa Civil ou vinhetas tocarem. Inicialmente usa streams gerados/silenciosos de placeholder até `T4.4`.
  * **DoD (Aceite):** Nenhuma chamada de áudio falha caso um asset ainda esteja em modo placeholder; legendas disparam corretamente.

- [ ] **T2F.2** `[SHOULD]` `[AGENTE-AUDIO-VFX]` **Implementar Shaders Cel-Shading, Estado Crítico & Chuva (`GL Compatibility`)**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `shaders/*.gdshader`, `shaders/cel_toon_base.tres`, `scripts/vfx/status_vfx_controller.gd`, `scenes/vfx/StatusVFXOverlay.tscn`
  * **Descrição:** Criar shaders compatíveis com `gl_compatibility` para:
    * **Cel-Shading Simples (`shaders/cel_toon.gdshader` + `shaders/cel_toon_base.tres`):** Material toon leve (bandas de sombreamento quantizadas para baixa resolução `640x360`, preservando leitura nítida de luz da vela vs. breu).
    * **Estados Críticos:** Visão borrada (`Sede < 15%`), tremor de tela (`Temp < 30%`), blackout de 2s (`Fadiga < 15%`), aberração cromática + vinheta de pânico (`Estresse > 80%`).
    * `[COULD]` Shader 2D de gotas de chuva no para-brisa para overlay do Menu do Carro no fim da tarde/tempestade.
  * **DoD (Aceite):** Todos os shaders (incluindo o toon) compilam sem erros em `GL Compatibility` e respondem a parâmetros normalizados `0.0–1.0`.

---

### ETAPA 3 — Mundo 3D Greybox, Personagem & Interfaces Hi-DPI
*Objetivo: Construir a cena 3D jogável com volumes greybox e toda a camada de UI em alta resolução desacoplada do `SubViewport 640x360`. **Roda em paralelo à Etapa 2**, conectando-se aos contratos congelados em `T0.2`.*

#### Trilha 3A — Jogador, Inventário Híbrido & Objetos Interativos (`AGENTE-3D-GAMEPLAY`)
- [ ] **T3A.1** `[MUST]` `[AGENTE-3D-GAMEPLAY]` **Implementar `Player.tscn` (Point & Click via `NavigationAgent3D`)**
  * **Dependências:** `T0.2`. *(Paralela às Etapas 2 e 3B/3C)*
  * **Escopo de Escrita:** `scenes/player/Player.tscn`, `scripts/player/player_controller.gd`
  * **Descrição:** Cápsula/boneco greybox 3D com `CharacterBody3D` + `NavigationAgent3D`. LMB no piso movimenta o personagem; LMB em `Interactable3D` navega até a distância de alcance e abre o Menu Contextual Radial; RMB cancela caminho. Aplicar modificadores de velocidade (`-30%` sede crítica, `-25%` segurando item de duas mãos, `-15%` ferimento leve, sem sprint com fome `<20%`) e ponto de acoplamento visual nas mãos para itens volumosos.
  * **DoD (Aceite):** Navegação fluida com desvio de obstáculos e cancelamento instantâneo no RMB.

- [ ] **T3A.2** `[MUST]` `[AGENTE-3D-GAMEPLAY]` **Implementar `HybridInventory.gd` & Base `Interactable3D.gd`**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `scripts/player/hybrid_inventory.gd`, `scripts/interactables/interactable_3d.gd`
  * **Descrição:**
    * `HybridInventory`: **4 slots de bolso** (fósforos, canivete, pilhas AA, calmantes, curativos, pastilhas de cloro, celular) + **1 slot ativo de mãos** (apenas 1 item volumoso ou recipiente `ContainerData` por vez: Balde, Garrafão 20L, Botijão P13, Caixa de Mantimentos).
    * `Interactable3D`: detecção de hover/raycast do mouse, contorno/highlight de foco, lista dinâmica de ações contextuais localizada por chaves `i18n`.
  * **DoD (Aceite):** Impossível pegar segundo item pesado com as mãos ocupadas sem soltar/depositar o atual.

- [ ] **T3A.3** `[MUST]` `[AGENTE-3D-GAMEPLAY]` **Criar Cenas Isoladas dos Interativos Domésticos (`interactables/*.tscn`)**
  * **Dependências:** `T3A.2`.
  * **Escopo de Escrita:** `scenes/interactables/*.tscn`, `scripts/interactables/*.gd`
  * **Descrição:** Criar cenas independentes (com mesh greybox substituível) para:
    * `CarInteractable` (abre Menu de Expedição no D0; exibe aviso de bloqueio pós-01:00) e `CarTrunkInteractable` (descarregamento físico pós-viagem via `StorageTransferUI`).
    * `FridgeInteractable` (abre `StorageTransferUI` + debita `-8%` frio residual), `PantryInteractable`, `ClayFilterInteractable` (usa `ContainerData`), `StoveInteractable` (usa `GasStoveSystem` + reparo de regulador), `TapInteractable`, `RainCollectZone`, `RadioInteractable`, `SofaInteractable` (`4.0x`), `BedInteractable` (`8.0x`), `WindowDoorInteractable`, `LeakZoneInteractable`, `CandleInteractable` (acende via `LightingAndBatterySystem`, duração 4h), `FamilyAlbumInteractable` (`10s` leitura → `-15%` estresse).
  * **DoD (Aceite):** Cada interativo é uma cena `.tscn` autocontida que emite/chama os respectivos sistemas da Etapa 2 via contrato.

#### Trilha 3B — Level Design Greybox, Câmera 640x360 & Iluminação (`AGENTE-LEVEL-DESIGN`)
- [ ] **T3B.1** `[MUST]` `[AGENTE-LEVEL-DESIGN]` **Construir Planta Greybox da Casa & Quintal (`HouseWorld.tscn`)**
  * **Dependências:** `T0.2`. *(Paralela à 3A e 3C)*
  * **Escopo de Escrita:** `scenes/world/HouseWorld.tscn`
  * **Descrição:** Modelar em *CSG/BoxMesh* a residência interiorana isométrica com visibilidade clara (paredes baixas/cutaway): Cozinha, Sala, Quarto, Banheiro, Área de Serviço, Garagem (vaga do carro), Varanda frontal, Quintal externo, Portão de saída (bloqueado às 01:00) e Lago ao fundo. Criar `Marker3D` nomeados para encaixe limpo dos `interactables/*.tscn` na Etapa 5.
  * **DoD (Aceite):** Todos os cômodos da Seção 5 e 7 existem com circulação ampla para evitar travamentos de `NavigationAgent3D`.

- [ ] **T3B.2** `[MUST]` `[AGENTE-LEVEL-DESIGN]` **Configurar Câmera Isométrica, `NavigationRegion3D` & Container `640x360` Nearest**
  * **Dependências:** `T3B.1`.
  * **Escopo de Escrita:** `scenes/world/IsometricCameraRig.tscn`, `scripts/world/isometric_camera_rig.gd`, `scenes/world/WorldViewportContainer.tscn`, `scenes/world/HouseWorld.tscn` *(apenas nó `NavigationRegion3D`)*
  * **Descrição:**
    * Câmera isométrica suave acompanhando o jogador com limites da propriedade + suporte a *raycast* preciso de clique do mouse convertendo coordenadas da tela nativa para o `SubViewport (640x360)`.
    * Configurar `SubViewportContainer` (`stretch = true`, `texture_filter = Nearest`) garantindo o look retrô 3D lo-fi sem afetar a UI externa.
    * Assar (`bake`) a `NavigationMesh` da casa + garagem + quintal.
  * **DoD (Aceite):** Raycast de clique no mouse acerta exatamente o ponto no piso 3D mesmo em janelas `1920x1080` ou `1280x720` apesar do `SubViewport 640x360`.

- [ ] **T3B.3** `[SHOULD]` `[AGENTE-LEVEL-DESIGN]` **Controlador de Iluminação da Rede, Velas & Subida do Lago 3D**
  * **Dependências:** `T3B.1`.
  * **Escopo de Escrita:** `scripts/world/world_lighting_controller.gd`, `scripts/world/weather_3d_controller.gd`, `scenes/world/WeatherEffects.tscn`
  * **Descrição:** Desligar luzes principais da casa no evento D1 10:00 e refletir os estados de `LightingAndBatterySystem` (zonas iluminadas por velas/lanterna vs. breu mínimo), partículas 3D leves de chuva/vendaval no quintal, e `[COULD]` animação do plano d'água do lago subindo até a beira da varanda no D2 23:00.
  * **DoD (Aceite):** Transição dia/noite/apagão perceptível mantendo legibilidade mínima de navegação ao acender vela ou lanterna.

#### Trilha 3C — UI/UX Desacoplada em Alta Resolução (`AGENTE-UI-DIEGETICA`)
*Regra Inviolável para todas as tarefas 3C: Nenhum texto literal hardcoded; todo `Label`/`RichTextLabel` usa `autowrap_mode = TextServer.AUTOWRAP_WORD_SMART`; raiz e listas usam `layout_direction = Control.LAYOUT_DIRECTION_LOCALE`; containers elásticos sem largura/altura travadas.*

- [ ] **T3C.1** `[MUST]` `[AGENTE-UI-DIEGETICA]` **Implementar `UIManager.gd`, `HUD.tscn` & Tela de Pausa/Status (`Espaço`)**
  * **Dependências:** `T0.2`. *(Usa convenção de chaves de `docs/CONTRACTS.md` e tema padrão temporário, rodando em paralelo com `T2E`; validado em `T5.2`)*.
  * **Escopo de Escrita:** `scripts/autoloads/ui_manager.gd`, `ui/hud/HUD.tscn`, `scripts/ui/hud.gd`, `ui/menus/PauseMenu.tscn`, `scripts/ui/pause_menu.gd`
  * **Descrição:** Criar `UILayer` (`CanvasLayer` fora do `SubViewport`) em resolução nativa contendo: Relógio D0/72h, Saldo R$, barras dos 5 status vitais com alertas visuais críticos, barra do Inventário Híbrido (4 bolsos + 1 mão), área de legendas e notificações de SMS/Rádio, e menu de pausa com `Espaço` exibindo resumo detalhado dos vitais e troca rápida de idioma.
  * **DoD (Aceite):** UI permanece perfeitamente nítida enquanto o mundo 3D atrás roda em `640x360 Nearest`; responde imediatamente a `NOTIFICATION_TRANSLATION_CHANGED`.

- [ ] **T3C.2** `[MUST]` `[AGENTE-UI-DIEGETICA]` **Implementar Menu Diegético do Carro (`CarExpeditionMenu.tscn`)**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `ui/menus/CarExpeditionMenu.tscn`, `scripts/ui/car_expedition_menu.gd`
  * **Descrição:** Construir interface estilo painel/prancheta automotiva fiel ao layout ASCII da Seção 3 do GDD: hora atual, saldo disponível (`LocalizationManager.format_currency`), medidor de porta-malas (`kg / 100 kg`), lista das 5 lojas com estado Aberto/Fechado calculado dinamicamente, carrinho de compras com custo, peso e tempo de fila por item, preview de tempo total da expedição e botões `[CONFIRMAR VIAGEM E COMPRAR]` / `[SAIR DO CARRO]`. Incluir overlay de transição escura ao confirmar viagem.
  * **DoD (Aceite):** Bloqueia adição de item se faltar dinheiro, espaço no porta-malas ou se a loja estiver fechada no horário atual/previsto.

- [ ] **T3C.3** `[MUST]` `[AGENTE-UI-DIEGETICA]` **Menu Contextual Radial, Transferência de Estoque & Sintonizador de Rádio**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `ui/components/RadialMenu.tscn`, `scripts/ui/radial_menu.gd`, `ui/menus/StorageTransferUI.tscn`, `scripts/ui/storage_transfer_ui.gd`, `ui/menus/RadioTunerUI.tscn`, `scripts/ui/radio_tuner_ui.gd`, `ui/components/DiegeticDialogBox.tscn`, `scripts/ui/diegetic_dialog_box.gd`
  * **Descrição:**
    * `RadialMenu`: aparece no clique em `Interactable3D` com opções contextuais (ex: "Beber", "Encher Balde", "Despejar Água Turva", "Abrir") e fecha com RMB.
    * `StorageTransferUI`: interface de transferência estrita **Inventário do Jogador (`4 Bolsos + 1 Slot de Mãos`) ↔ 1 Contêiner Aberto por vez** (*Porta-Malas* **OU** *Geladeira*, exibindo `Frio Residual %`, **OU** *Despensa*). **Proibido** transferir diretamente entre Porta-Malas ↔ Geladeira/Despensa sem caminhar fisicamente carregando o item na mão (`-25%` velocidade).
    * `RadioTunerUI`: dial de sintonia entre frequência da Defesa Civil e rádio musical, exibindo legendas localizadas.
  * **DoD (Aceite):** Todas as telas fecham limpas no RMB, aceitam navegação integral por mouse e `StorageTransferUI` impõe o fluxo físico via mãos/bolsos do jogador.

- [ ] **T3C.4** `[SHOULD]` `[AGENTE-UI-DIEGETICA]` **Telas de Menu Principal, Game Over & Vitória da Demo (com Seletor de Idioma)**
  * **Dependências:** `T0.2`.
  * **Escopo de Escrita:** `ui/menus/MainMenu.tscn`, `scripts/ui/main_menu.gd`, `ui/menus/GameOverScreen.tscn`, `scripts/ui/game_over_screen.gd`, `ui/menus/VictoryDemoScreen.tscn`, `scripts/ui/victory_demo_screen.gd`
  * **Descrição:** Menu inicial com seleção de idioma em tempo real (`pt_BR`, `en`, `es`), botão Iniciar / Créditos / Sair; telas de Game Over exibindo a causa localizada (Sede, Fome, Hipotermia, Surto Psicótico); tela de Vitória da Demo às 72h com o gancho narrativo da sirene e resgate fantasma.
  * **DoD (Aceite):** Trocar idioma no Menu Principal ou Pausa atualiza 100% dos textos sem reiniciar o jogo.

---

### ETAPA 4 — Convergência & Substituição por Assets Curados *(5 Trilhas Paralelas)*
*Objetivo: Assim que o Humano/PO concluir `T1.H1`/`T1.H2` e as cenas da Etapa 3 estiverem prontas, 5 agentes atuam em paralelo substituindo greyboxes, ícones, fontes e áudio placeholders pelos assets reais.*

- [ ] **T4.1a** `[MUST]` `[AGENTE-LEVEL-DESIGN]` **Asset Pass 3D & Cel-Shading do Cenário (`HouseWorld.tscn`)**
  * **Dependências:** `T1.H1`, `T2F.2`, `T3B.1`, `T3B.2`.
  * **Escopo de Escrita:** `scenes/world/HouseWorld.tscn`, `res://assets/models/environment/**` (configurações `.import`)
  * **Descrição:** Substituir blocos arquitetônicos e mobília estática pelos `.glb` curados pelo Humano, aplicar o material **cel-shading simples** (`shaders/cel_toon_base.tres`) calibrado para `GL Compatibility` e `640x360 Nearest`, e re-assar (`rebake`) a `NavigationMesh`.
  * **DoD (Aceite):** Cenário estilizado com cel-shading rodando estável no `SubViewport 640x360` sem buracos de `NavMesh`.

- [ ] **T4.1b** `[MUST]` `[AGENTE-3D-GAMEPLAY]` **Asset Pass 3D & Cel-Shading do Jogador & Objetos Interativos**
  * **Dependências:** `T1.H1`, `T2F.2`, `T3A.1`, `T3A.3`.
  * **Escopo de Escrita:** `scenes/player/Player.tscn`, `scenes/interactables/*.tscn`, `res://assets/models/props/**`
  * **Descrição:** Substituir os meshes greybox do protagonista, carro, porta-malas, botijão P13, filtro de barro, geladeira, fogão, baldes e rádio pelos modelos curados, aplicando o material cel-shading (`shaders/cel_toon_base.tres`) e mantendo os `CollisionShape3D` e scripts intactos.
  * **DoD (Aceite):** Itens carregáveis encaixam corretamente no ponto de mãos do jogador sem clipping severo e com silhueta cel-shaded legível.

- [ ] **T4.2** `[SHOULD]` `[AGENTE-I18N]` **Vincular Fontes Multi-Alfabeto & Validar Shaping Complexo**
  * **Dependências:** `T1.H2`, `T2E.2`.
  * **Escopo de Escrita:** `ui/themes/main_theme.tres`, `res://assets/fonts/**`
  * **Descrição:** Configurar a fonte primária e a cadeia `Font.fallbacks` com `Noto Sans` (Cirílico, Devanagari, CJK, Árabe). Validar no Godot que `TextServerAdvanced` (ICU + HarfBuzz) preserva ligaduras e *shirorekha* em Hindi/Devanagari e espelhamento RTL.
  * **DoD (Aceite):** Zero caracteres *tofu* (`□`) e zero ligaduras quebradas em testes visuais de `pt_BR`, `en`, `es`, `ru`, `ja`, `hi`, `ar`.

- [ ] **T4.3** `[MUST]` `[AGENTE-UI-DIEGETICA]` **Vincular Ícones 2D e Texturas Finais nos Recursos & UI**
  * **Dependências:** `T1.H1`, `T2B.1`, `T3C.1`, `T3C.2`, `T3C.3`.
  * **Escopo de Escrita:** `resources/items/*.tres` (apenas campo `icon`), `ui/**/*.tscn` (texturas visuais)
  * **Descrição:** Atribuir os ícones curados em cada `ItemData` e texturas de painel/prancheta nos menus Hi-DPI. *(Executa depois de `T2B.1` finalizar os `.tres` para não gerar conflito com `AGENTE-LOGISTICA-D0`)*.
  * **DoD (Aceite):** Todos os itens do catálogo possuem ícone nítido no inventário, menu do carro e menu de transferência.

- [ ] **T4.4** `[MUST]` `[AGENTE-AUDIO-VFX]` **Vincular Áudios Curados no `AudioManager` & Sincronizar Legendas**
  * **Dependências:** `T1.H1`, `T2F.1`.
  * **Escopo de Escrita:** `resources/audio/sound_bank.tres`, `scripts/autoloads/audio_manager.gd`
  * **Descrição:** Substituir os placeholders de áudio pelos `.ogg`/`.wav` curados (SMS alarme, sirenes, viagem de carro, rádio, tempestade, passos, utilidades), calibrar volumes de mixagem por bus e ajustar timestamps das legendas traduzidas.
  * **DoD (Aceite):** Nenhum aviso de stream ausente; todas as falas/rádios exibem legendas no idioma ativo.

---

### ETAPA 5 — Montagem Mestra, QA Automatizado & Simulação de Balanceamento
*Objetivo: Unificar todas as cenas em `Main.tscn` em ponto único livre de conflitos e executar validação rigorosa automatizada.*

- [ ] **T5.1** `[MUST]` `[AGENTE-ARQUITETURA]` **Montagem Final de `Main.tscn`, Registro `.translation` & Smoke Check**
  * **Dependências:** Conclusão de todas as tarefas `[MUST]` (e `[SHOULD]` selecionadas) das Etapas 2, 3 e 4 (`T2A–T2F`, `T3A–T3C`, `T4.1a–T4.4`).
  * **Escopo de Escrita:** `scenes/Main.tscn`, `scripts/main.gd`, `project.godot` (definir `run/main_scene` e lista de arquivos `.translation` compilados).
  * **Descrição:** Instanciar `WorldViewportContainer` (`SubViewport 640x360` + `HouseWorld` + `Player` + `interactables` posicionados nos `Marker3D`), `UILayer` (`HUD`, `CarExpeditionMenu`, `RadialMenu`, `StorageTransferUI`, `RadioTunerUI`, `MainMenu`, `PauseMenu`, `GameOverScreen`, `VictoryDemoScreen`) e `StatusVFXOverlay`. Executar `godot --headless --import` para compilar `translations.csv` e registrar as traduções em `project.godot`.
  * **DoD (Aceite):** Jogo inicializa em `MainMenu`, transita para `D0 07:00`, percorre fluxo completo até `D4 01:00` sem erros no console.

- [ ] **T5.2** `[MUST]` `[AGENTE-QA]` **Suíte Automatizada Headless de Regras, Economia & Auditoria i18n**
  * **Dependências:** `T5.1`. *(Paralela a `T5.3` usando 2 instâncias de `AGENTE-QA`)*
  * **Escopo de Escrita:** `tests/unit/*.gd`, `tests/integration/*.gd`, `tests/i18n_audit.gd`, `tests/run_all.gd`
  * **Descrição:** Criar runner executado via `godot --headless -s res://tests/run_all.gd` cobrindo:
    1. **Testes D0:** Limite `R$ 650,00`, `100 kg`, horários escalonados das 5 lojas (incluindo `08:30`, `16:30`, `17:00`, `19:00`, `20:00`, `21:00`), soma viagem + fila por item, bloqueio exato às `01:00`, e bloqueio de transferência direta Porta-Malas → Geladeira no `StorageTransferUI`.
    2. **Testes Timeline:** Disparo dos 18 eventos do D0 ao D4 e emissão de `hour_passed` inclusive com saltos `4x`/`8x` e `advance_minutes_instant`.
    3. **Testes Utilidades & Vitais:** `ContainerData` + Filtro de barro (`8L`, `1L/15s`), água crua causando desidratação/náusea, geladeira (`-1%/h`, `-8%` abertura), iluminação (`LightingAndBatterySystem`: vela 4h + lanterna + pilhas AA), reparo de regulador P13, tratamento de ferimento leve com curativos, morte por sede `0%` (3h), hipotermia `<10%`, surto `100%` (1h).
    4. **Auditoria Automática i18n:** Varrer todas as `.tscn` e `.gd` garantindo: zero strings visíveis sem `tr()`, `100%` dos `Label`/`RichTextLabel` com `AUTOWRAP_WORD_SMART`, `LAYOUT_DIRECTION_LOCALE` na UI, e verificação de não-clipping com strings simuladas `+40%`.
  * **DoD (Aceite):** 100% dos testes unitários, de integração e auditoria i18n passam com exit code `0`.

- [ ] **T5.3** `[SHOULD]` `[AGENTE-QA]` **Simulador Headless de Balanceamento & Relatório de Curva 72h**
  * **Dependências:** `T5.1`. *(Paralela a `T5.2`)*
  * **Escopo de Escrita:** `tests/balance/d0_d3_simulation.gd`, `docs/QA_REPORT.md`
  * **Descrição:** Simular múltiplos arquétipos de jogador no D0 (ex: *Foco Atacadão até 21h*, *Foco Disk-Gás + Ferragens antes das 17h*, *Jogador Despreparado*) atravessando as 72 horas simuladas, verificando se a combinação de `R$ 650,00` + `100 kg` + janela comercial escalonada `07:00–21:00` (e organização `21:00–01:00`) gera tensão real sem ser matematicamente impossível nem trivial demais, além de checar duração real de partida (~30–32 min).
  * **DoD (Aceite):** Relatório `docs/QA_REPORT.md` publicado com métricas de sobrevivência por estratégia e ajustes numéricos recomendados caso haja gargalos.

### Checkpoint Final de Aceite (Opcional — Revisão do PO)
- [ ] **T5.H1** `[SHOULD]` `[HUMANO-PO]` **Validação Subjetiva de Game Feel & Atmosfera (Vertical Slice)**
  * **Dependências:** `T5.2`, `T5.3`.
  * **Descrição:** Revisão humana de uma sessão ou cenários-chave (`pt_BR`, `en`, `es`) para aprovar legibilidade da UI sobre o mundo `640x360`, clareza do painel do carro e clima de tensão. *(Nota: Qualquer ajuste apontado volta como micro-tarefa para o agente especialista correspondente).*

---

## 4. Guardrails de Escopo (`Won't Have` — Proibido Implementar)

Para evitar desperdício de trabalho paralelo ou *scope creep* fora do Vertical Slice definido na Seção 11 do GDD, **nenhum agente** deve implementar:
* ❌ Dublagem em múltiplos idiomas (manter áudio atmosférico em PT-BR + estática + legendas traduzidas via CSV).
* ❌ Mapa de direção 3D ou minigame de dirigir o carro.
* ❌ NPCs atendentes modelados em 3D nas lojas.
* ❌ Exploração a pé além dos limites do portão da propriedade.
* ❌ Migração prematura de CSV para `.po`/Gettext com plurais russos no Vertical Slice *(apenas manter código pronto sem concatenações; `.po` fica para a versão comercial)*.

---

## 5. Definição Global de Pronto (Definition of Done — DoD)
Uma tarefa só pode ser marcada como concluída (`[x]`) quando:
1. Todos os arquivos criados/editados pertencem **estritamente** ao escopo de escrita do agente atribuído.
2. Nenhuma string exibida ao jogador está hardcoded fora de `localization/translations.csv`.
3. Toda UI adicionada respeita `AUTOWRAP_WORD_SMART`, `LAYOUT_DIRECTION_LOCALE` e containers elásticos.
4. O projeto valida em `godot --headless --quit` sem novos erros ou warnings de script quebrado.

---

## 6. Guia de Disparo Paralelo (Orquestração por Lotes)

| Lote de Disparo | Tarefas Disparadas Simultaneamente | Máx. Agentes em Paralelo | Condição de Gatilho |
| :--- | :--- | :---: | :--- |
| **Lote 0 (Start)** | `T0.1` + `T0.2` | 2 agentes | Imediato |
| **Lote 1 (Curadoria + Core)** | Humano (`T1.H1`, `T1.H2`) **+** Agentes (`T2A.1`, `T2B.1`, `T2C.1`, `T2D.1`, `T2D.2`, `T2D.3`, `T2D.4`, `T2E.1`, `T2F.1`, `T2F.2`, `T3A.1`, `T3A.2`, `T3B.1`, `T3C.1`, `T3C.2`, `T3C.3`, `T3C.4`) | até 17 agentes + 1 Humano | `T0.1` libera Humano; `T0.2` libera todos os agentes técnicos |
| **Lote 2 (Sub-ondas 2/3)** | `T2A.2`, `T2B.2`, `T2C.2`, `T2E.2`, `T3A.3`, `T3B.2`, `T3B.3` | até 7 agentes | Conclusão das respectivas sub-dependências do Lote 1 |
| **Lote 3 (Asset Pass)** | `T4.1a`, `T4.1b`, `T4.2`, `T4.3`, `T4.4` | 5 agentes | Curadoria humana (`T1.H1`/`T1.H2`) + Lotes 1 e 2 |
| **Lote 4 (Integração)** | `T5.1` | 1 agente (ponto único de `Main.tscn`) | Conclusão do Lote 3 |
| **Lote 5 (QA & Balanço)** | `T5.2` + `T5.3` | 2 agentes | Conclusão de `T5.1` |

