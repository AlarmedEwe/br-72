# Manifesto de Curadoria de Assets — *72 Horas* (`BR 72`)

* **Tarefa:** `T0.1` (`AGENTE-SCOUT`) → Entrega para `T1.H1` & `T1.H2` (`HUMANO-PO`)
* **Fonte de Verdade:** `docs/GDD.md` e `TASKS.md`
* **Engine / Renderização:** Godot 4.6 (`GL Compatibility`, Jolt Physics)
* **Pipeline Visual:** Mundo 3D Low-Poly com Cel-Shading simples em `SubViewport` `640x360` (`Nearest`) + Camada `UILayer` desacoplada em resolução nativa Hi-DPI (`1920x1080`+)
* **Status da Curadoria:** `EM ABERTO` *(aguardando preenchimento pelo Humano/PO)*

---

## 1. Regras Técnicas & Orçamento de Produção

Estas especificações garantem importação limpa no Godot 4.6 (`GL Compatibility`), estabilidade de FPS e coerência estética entre o visual retrô lo-fi do cenário 3D e a nitidez da interface multi-alfabeto.

### 1.1 Modelos 3D (`.glb`)
* **Formato Obrigatório:** `.glb` (**glTF 2.0 Binary** com texturas embutidas ou materiais simples). Evitar `.fbx` ou `.obj` soltos.
* **Escala & Orientação (Padrão Godot):**
  * Escala métrica real: **`1 unidade = 1 metro`** (ex.: protagonista `~1.75m`, porta `~2.10m`, balde `~0.35m`, carro `~3.90m`).
  * **Pivô na base (`Y = 0`)** centralizado em `X/Z`, salvo portas/janelas/tampa de porta-malas (pivô na dobradiça para rotação direta).
  * **Frente voltada para `-Z`** (padrão Godot), com escala aplicada (`1, 1, 1`) e rotações zeradas.
* **Orçamento Low-Poly (`640x360 Nearest`):**
  * Props pequenos / carregáveis (vela, rádio, balde, filtro, botijão): **100 – 500 triângulos**.
  * Mobília / eletrodomésticos (geladeira, fogão, sofá, cama, pia): **300 – 1.200 triângulos**.
  * Protagonista e Carro Popular: **1.500 – 3.500 triângulos**.
  * Estrutura modular completa da casa + quintal: **≤ 10.000 triângulos** no total.
* **Materiais para Cel-Shading Simples (`shaders/cel_toon_base.tres`):**
  * Preferir **cores sólidas / paleta colorida (`color palette` 128×128 ou 256×256)** ou *vertex colors* com silhuetas bem definidas.
  * Evitar mapas pesados (Normal Map 4K, Roughness complexo ou PBR realista) — serão substituídos ou simplificados pelo shader toon em `T4.1a`/`T4.1b`.
  * Partes articuláveis (porta da geladeira, tampa do porta-malas, folhas de porta/janela) devem ser **nós filhos separados** dentro do `.glb`.

### 1.2 Ícones 2D & Texturas de UI (`.png`)
* **Formato:** `.png` com canal alfa (fundo transparente), compressão lossless.
* **Resolução Hi-DPI:**
  * Ícones de itens e status vitais: **`128x128` ou `256x256` px** (nítidos em monitores 1080p/1440p/4K na `UILayer` fora do `SubViewport`).
  * Texturas de painéis diegéticos (prancheta do carro, papel de aviso, dial de rádio): **`512x512` a `1024x1024` px** (ou compatíveis com `NinePatchRect`).
* **Direção Visual:** Silhuetas claras, traço consistente e alto contraste para leitura instantânea no inventário (4 bolsos + 1 mão) e no menu do carro.

### 1.3 Fontes Multi-Alfabeto (`.ttf` / `.otf` — `T1.H2`)
* **Formato:** `.ttf` ou `.otf` estáticos (evitar *variable fonts* se causarem inconsistência; baixar pesos `Regular` e `Bold` separados).
* **Licença:** `OFL` (SIL Open Font License 1.1) ou `Apache 2.0`.
* **Cobertura Obrigatória:**
  * **Primária (Latim):** Bloco Latin-1 + Latin Extended-A completo (`pt_BR`: `ç, ã, õ, á, é, í, ó, ú, â, ê, ô`; `en`; `es`: `ñ, ü, ¿, ¡`).
  * **Fallbacks (Arquitetura i18n):**
    * **Cirílico (`ru`):** `Noto Sans` (ou `PT Sans`).
    * **Devanagari (`hi`):** `Noto Sans Devanagari` **com tabelas OpenType `GSUB` e `GPOS` intactas** (exigido pelo `TextServerAdvanced` ICU + HarfBuzz para *shirorekha* e ligaduras).
    * **CJK (`ja`, `zh_CN`):** `Noto Sans CJK JP/SC` ou `DotGothic16`.
    * **Árabe / RTL (`ar`):** `Noto Sans Arabic`.

### 1.4 Áudio, SFX & Rádio (`.ogg` / `.wav`)
* **Taxa de Amostragem:** **`44.1 kHz`** padrão em todos os arquivos.
* **`.ogg` (Ogg Vorbis, 128–192 kbps):** Obrigatório para **loops longos, ambiências (chuva, vendaval, sirenes, estática), faixa musical e transmissões de rádio**. Loops devem ter corte limpo (*seamless loop*).
* **`.wav` (PCM 16-bit):** Obrigatório para **SFX curtos** (cliques de UI, passos, fósforo, água, batidas na porta, porta da geladeira, alarme SMS). Preferir **Mono** para SFX 3D espaciais e **Estéreo** para UI/alertas globais.
* **Normalização:** Manter pico máximo em torno de `-1 dBFS` a `-3 dBFS` sem *clipping*; a mixagem final ocorre nos buses do `AudioManager` (`Master`, `Ambience`, `SFX`, `Radio`, `UI`).

### 1.5 Licenças Aceitas
| Licença | Permitida? | Obrigação de Crédito |
| :--- | :---: | :--- |
| **`CC0` (Domínio Público)** | Sim (Preferencial) | Não obrigatória (registrar `CC0` + URL por organização). |
| **`CC-BY 4.0` / `CC-BY 3.0`** | Sim | **Obrigatória:** preencher autor, título e link na coluna `Licença / Crédito` para os créditos do jogo. |
| **`OFL 1.1` / `Apache 2.0` / `MIT`** | Sim | Manter arquivo de licença/atribuição na documentação de créditos. |
| **`CC-BY-NC` / `ND` / Editorial** | **NÃO** | **Proibido** — bloqueia eventual publicação comercial pós-Jam. |

---

## 2. Resumo Quantitativo do Manifesto

| Categoria | MUST | SHOULD | COULD | Total | Tarefa Destino |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **A. 3D Ambiente & Estrutura da Casa** | 6 | 3 | 1 | **10** | `T1.H1` → `T4.1a` |
| **B. 3D Personagem & Props Interativos** | 15 | 3 | 2 | **20** | `T1.H1` → `T4.1b` |
| **C. 2D Ícones & Texturas de UI** | 29 | 3 | 1 | **33** | `T1.H1` → `T4.3` |
| **D. Fontes Multi-Alfabeto** | 1 | 4 | 0 | **5** | `T1.H2` → `T4.2` |
| **E. Áudio, SFX & Rádio** | 11 | 5 | 1 | **17** | `T1.H1` → `T4.4` |
| **TOTAL GERAL** | **62** | **18** | **5** | **85** | — |

---

## 3. Tabelas Checklist por Categoria

### A. 3D Ambiente & Estrutura da Casa (Interior Paulista)

| ID | Asset | Prioridade | Especificação Técnica | Termos de Busca & Fontes Sugeridas | Caminho Exato de Destino | Status | Licença / Crédito |
| :--- | :--- | :---: | :--- | :--- | :--- | :---: | :--- |
| `ENV-01` | Paredes & Piso Cutaway (Kit Modular) | `MUST` | `.glb`, ≤ 3.500 tris total, paredes baixas/cutaway (`1u=1m`, `Y=0`), módulos de piso cerâmico (casa) e cimentado (garagem/serviço), reboco claro. | Kenney (`Furniture Kit`, `Modular Buildings`), Quaternius (`Modular House`), Poly Pizza: *"low poly modular house walls floor"* | `res://assets/models/environment/house_walls_floors_kit.glb` | `[ ]` | |
| `ENV-02` | Telhado Cutaway / Beiral Cerâmico | `SHOULD` | `.glb`, ≤ 1.500 tris, telhas coloniais/cerâmicas apenas nas bordas/beiral sem obstruir a visão isométrica interna. | Poly Pizza, Sketchfab CC0: *"low poly terracotta roof tiles cutaway"*, *"brazilian roof tiles low poly"* | `res://assets/models/environment/house_roof_cutaway.glb` | `[ ]` | |
| `ENV-03` | Portas Articuláveis (Interna & Varanda) | `MUST` | `.glb`, ≤ 400 tris, folha da porta como nó separado do batente com pivô na dobradiça (`Y=0`, altura `2.1m`). | Kenney (`Furniture Kit`), Quaternius: *"low poly door frame hinged"* | `res://assets/models/environment/door_hinged.glb` | `[ ]` | |
| `ENV-04` | Janelas Articuláveis (Veneziana / Vidro) | `MUST` | `.glb`, ≤ 500 tris, folhas móveis separadas do marco para estado trancado/destrancado e tremor no vendaval (D1 22:00). | Kenney, Sketchfab CC0, Poly Pizza: *"low poly shutter window"*, *"brazilian window low poly"* | `res://assets/models/environment/window_hinged.glb` | `[ ]` | |
| `ENV-05` | Estrutura da Garagem Coberta | `MUST` | `.glb`, ≤ 1.200 tris, piso cimentado, pilares simples e cobertura parcial aberta para estacionamento do carro popular (`~4.5x3.5m`). | Kenney (`City Kit Suburban`), Poly Pizza: *"low poly carport garage"* | `res://assets/models/environment/garage_structure.glb` | `[ ]` | |
| `ENV-06` | Varanda Frontal (Piso, Mureta & Pilares) | `MUST` | `.glb`, ≤ 1.200 tris, varanda de casa interiorana voltada para o quintal/lago, espaço livre para circulação e batidas D3. | Kenney, Quaternius, Poly Pizza: *"low poly house porch veranda"* | `res://assets/models/environment/front_veranda.glb` | `[ ]` | |
| `ENV-07` | Portão do Quintal (Grade Metálica) | `MUST` | `.glb`, ≤ 600 tris, portão frontal de ferro/grade (`~3.0m` largura) com folha articulável/deslizante (bloqueado às 01:00). | Kenney (`City Kit`), Sketchfab CC0: *"low poly metal driveway gate"*, *"iron fence gate"* | `res://assets/models/environment/yard_gate.glb` | `[ ]` | |
| `ENV-08` | Quintal Externo, Muro & Vegetação | `SHOULD` | `.glb`, ≤ 2.000 tris, terreno gramado/terra batida, muro de alvenaria e 2–3 arbustos/árvores low-poly simples. | Kenney (`Nature Kit`), Quaternius (`Ultimate Nature Pack`): *"low poly yard grass wall bush"* | `res://assets/models/environment/yard_terrain_foliage.glb` | `[ ]` | |
| `ENV-09` | Plano d'Água & Margem do Lago | `COULD` | `.glb`, ≤ 400 tris, plano subdividido simples para animar subida vertical do lago até a varanda no D2 23:00. | Kenney (`Nature Kit`), Poly Pizza: *"low poly water plane lake shore"* | `res://assets/models/environment/lake_water_plane.glb` | `[ ]` | |
| `ENV-10` | Telha Rachada / Goteira & Poça na Sala | `SHOULD` | `.glb`, ≤ 300 tris, conjunto com telha quebrada/mancha de teto e poça plana no chão (evento D3 18:00). | Poly Pizza, Sketchfab CC0: *"low poly water puddle"*, *"broken roof tile"* | `res://assets/models/environment/cracked_tile_leak.glb` | `[ ]` | |

---

### B. 3D Personagem & Props Interativos

| ID | Asset | Prioridade | Especificação Técnica | Termos de Busca & Fontes Sugeridas | Caminho Exato de Destino | Status | Licença / Crédito |
| :--- | :--- | :---: | :--- | :--- | :--- | :---: | :--- |
| `PRP-01` | Protagonista Low-Poly | `MUST` | `.glb`, 1.500–3.000 tris, altura `1.75m`, `Y=0`, frente `-Z`; preferencialmente rigged (idle, walk, carry) ou malha T/A-pose compatível com Mixamo. | Quaternius (`Universal Base Characters`), Kenney (`Blocky/Mini Characters`), KayKit: *"low poly casual human character rigged"* | `res://assets/models/player/protagonist.glb` | `[ ]` | |
| `PRP-02` | Carro Popular (Porta-Malas Separável) | `MUST` | `.glb`, 1.500–3.500 tris, hatchback popular (`~3.9m`), tampa do porta-malas como nó filho separado com pivô superior para abrir no descarregamento. | Kenney (`Car Kit`), Quaternius (`Ultimate Vehicles`), Sketchfab CC0: *"low poly hatchback car openable trunk"* | `res://assets/models/props/car_popular.glb` | `[ ]` | |
| `PRP-03` | Filtro de Barro Tradicional Paulista | `MUST` | `.glb`, 200–500 tris, altura `~0.55m`, cerâmica terracota em 2 reservatórios empilhados, tampa e torneirinha preta/branca. | Sketchfab CC0, Poly Pizza: *"filtro de barro low poly"*, *"terracotta clay water filter"* | `res://assets/models/props/clay_water_filter.glb` | `[ ]` | |
| `PRP-04` | Botijão P13 + Regulador/Mangueira | `MUST` | `.glb`, 250–600 tris, altura `~0.48m`, cilindro doméstico padrão BR (13kg) com nó separado ou anexo de mangueira + registro regulador. | Sketchfab CC0, Poly Pizza: *"botijao de gas low poly"*, *"propane gas cylinder regulator"* | `res://assets/models/props/gas_cylinder_p13.glb` | `[ ]` | |
| `PRP-05` | Fogão 4 Bocas Doméstico | `MUST` | `.glb`, 400–900 tris, `~0.55x0.60x0.85m`, fogão branco/inox com 4 bocas, forno e grade superior. | Kenney (`Furniture Kit`), Quaternius, Poly Pizza: *"low poly gas stove 4 burner"* | `res://assets/models/props/gas_stove_4burner.glb` | `[ ]` | |
| `PRP-06` | Geladeira Doméstica (Porta Separável) | `MUST` | `.glb`, 400–900 tris, altura `~1.70m`, porta como nó filho separado com pivô na lateral para abrir/fechar (`-8%` frio). | Kenney (`Furniture Kit`), Quaternius: *"low poly fridge openable door"* | `res://assets/models/props/fridge.glb` | `[ ]` | |
| `PRP-07` | Garrafão de Água 20L | `MUST` | `.glb`, 150–400 tris, altura `~0.48m`, galão azul translúcido/cel-shaded (carregável com 2 mãos, 21 kg). | Poly Pizza, Sketchfab CC0: *"low poly 20l water jug"*, *"water dispenser bottle"* | `res://assets/models/props/water_jug_20l.glb` | `[ ]` | |
| `PRP-08` | Balde Plástico 15L | `MUST` | `.glb`, 150–350 tris, altura `~0.35m`, balde com alça e plano interno opcional de água (chuva/goteira/transporte). | Poly Pizza, Kenney, Sketchfab CC0: *"low poly plastic bucket handle"* | `res://assets/models/props/plastic_bucket_15l.glb` | `[ ]` | |
| `PRP-09` | Caixa de Mantimentos | `MUST` | `.glb`, 100–350 tris, `~0.45x0.35x0.30m`, caixa de papelão/plástico com mantimentos visíveis no topo (item de 2 mãos). | Kenney (`Food Kit` / `Survival Kit`), Poly Pizza: *"low poly grocery cardboard box crate"* | `res://assets/models/props/grocery_box.glb` | `[ ]` | |
| `PRP-10` | Rádio a Pilha Portátil | `MUST` | `.glb`, 150–400 tris, `~0.28x0.18m`, rádio retrô com antena telescópica e dial frontal. | Poly Pizza, Sketchfab CC0: *"low poly portable vintage radio"* | `res://assets/models/props/battery_radio.glb` | `[ ]` | |
| `PRP-11` | Vela com Suporte / Pires | `MUST` | `.glb`, 100–250 tris, `~0.18m` altura, vela branca sobre pires simples (ponto de luz no pavio). | Poly Pizza, Kenney, Quaternius: *"low poly candle holder saucer"* | `res://assets/models/props/candle_holder.glb` | `[ ]` | |
| `PRP-12` | Lanterna Tática | `SHOULD` | `.glb`, 100–300 tris, `~0.20m`, lanterna cilíndrica preta robusta (mesa/mão). | Kenney (`Survival Kit`), Poly Pizza: *"low poly tactical flashlight"* | `res://assets/models/props/tactical_flashlight.glb` | `[ ]` | |
| `PRP-13` | Sofá da Sala | `MUST` | `.glb`, 400–1.000 tris, `~1.90x0.85x0.85m`, sofá 2–3 lugares simples para descanso (`4.0x`). | Kenney (`Furniture Kit`), Quaternius (`Ultimate Interior`): *"low poly living room sofa couch"* | `res://assets/models/props/living_room_sofa.glb` | `[ ]` | |
| `PRP-14` | Cama (Quarto) | `MUST` | `.glb`, 400–1.000 tris, `~2.00x1.10x0.65m`, cama simples com colchão e travesseiro para dormir (`8.0x`). | Kenney (`Furniture Kit`), Quaternius: *"low poly single bed"* | `res://assets/models/props/bedroom_bed.glb` | `[ ]` | |
| `PRP-15` | Pia de Cozinha & Torneira | `MUST` | `.glb`, 400–900 tris, `~1.20x0.60x0.88m`, gabinete de pia com cuba inox e torneira articulada/fixa. | Kenney (`Furniture Kit`), Quaternius: *"low poly kitchen sink faucet"* | `res://assets/models/props/kitchen_sink_tap.glb` | `[ ]` | |
| `PRP-16` | Despensa / Armário de Cozinha | `MUST` | `.glb`, 300–800 tris, `~1.00x0.50x1.85m`, armário alto ou estante de mantimentos não perecíveis. | Kenney (`Furniture Kit`), Quaternius: *"low poly kitchen pantry cabinet"* | `res://assets/models/props/pantry_cabinet.glb` | `[ ]` | |
| `PRP-17` | Lona Preta Reforçada | `SHOULD` | `.glb`, 150–400 tris, conter 2 meshes ou variantes: rolo dobrado (inventário/chão) e lona estendida (vedação da goteira D3 18:00). | Sketchfab CC0, Poly Pizza: *"low poly black tarp sheet folded"* | `res://assets/models/props/black_tarp.glb` | `[ ]` | |
| `PRP-18` | Álbum de Família / Livro | `SHOULD` | `.glb`, 100–250 tris, `~0.30x0.22m`, álbum/livro de capa dura apoiado na mesa da sala (`-15%` estresse). | Kenney, Poly Pizza, Sketchfab CC0: *"low poly photo album book"* | `res://assets/models/props/family_album_book.glb` | `[ ]` | |
| `PRP-19` | Conjunto de Banheiro (Pia/Torneira/Vaso) | `COULD` | `.glb`, 400–900 tris, pia de banheiro com torneira funcional da caixa d'água + vaso sanitário. | Kenney (`Furniture Kit`), Quaternius: *"low poly bathroom sink toilet"* | `res://assets/models/props/bathroom_sink_set.glb` | `[ ]` | |
| `PRP-20` | Mesa de Jantar & Cadeiras | `COULD` | `.glb`, 400–900 tris, mesa de cozinha simples com 2–4 cadeiras (apoio visual para filtro de barro/rádio). | Kenney (`Furniture Kit`), Quaternius: *"low poly dining table chairs"* | `res://assets/models/props/dining_table_chairs.glb` | `[ ]` | |

---

### C. 2D Ícones & Texturas de UI (Hi-DPI)

> **Convenção de Pastas:** Todos os itens abaixo ficam em `res://assets/icons/**` para alinhamento estrito com o escopo de `T1.H1` e `T4.3`.

| ID | Asset | Prioridade | Especificação Técnica | Termos de Busca & Fontes Sugeridas | Caminho Exato de Destino | Status | Licença / Crédito |
| :--- | :--- | :---: | :--- | :--- | :--- | :---: | :--- |
| `ICO-01` | Mantimentos Avulsos *(Mercadinho)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, sacola/pacote básico de mercado. | Game-icons.net (CC-BY), Kenney (`Game Icons`), OpenGameArt: *"groceries bag icon"* | `res://assets/icons/items/icon_groceries_misc.png` | `[ ]` | |
| `ICO-02` | Bolachas *(Mercadinho — Seco)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, pacote de biscoito/bolacha cream cracker. | Game-icons.net, Kenney, Flaticon CC0/OpenGameArt: *"crackers biscuit icon"* | `res://assets/icons/items/icon_crackers.png` | `[ ]` | |
| `ICO-03` | Café em Pó *(Mercadinho)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, pacote de café ou grãos. | Game-icons.net, OpenGameArt: *"coffee bag beans icon"* | `res://assets/icons/items/icon_coffee.png` | `[ ]` | |
| `ICO-04` | Caixa de Fósforos *(Mercadinho)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, caixa de fósforos com palito. | Game-icons.net (`match-head`), OpenGameArt: *"matchbox matches icon"* | `res://assets/icons/items/icon_matches.png` | `[ ]` | |
| `ICO-05` | Pilhas AA *(Mercadinho)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, par/cartela de pilhas AA. | Game-icons.net (`battery-pack`), Kenney: *"aa battery icon"* | `res://assets/icons/items/icon_batteries_aa.png` | `[ ]` | |
| `ICO-06` | Fardo Água Mineral 6x1.5L *(Atacadão)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, fardo plástico com garrafas d'água. | Game-icons.net (`water-bottle`), OpenGameArt: *"water bottle pack icon"* | `res://assets/icons/items/icon_water_pack_6x15l.png` | `[ ]` | |
| `ICO-07` | Arroz 5kg *(Atacadão)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, saco de arroz 5kg. | Game-icons.net, OpenGameArt: *"rice bag sack icon"* | `res://assets/icons/items/icon_rice_5kg.png` | `[ ]` | |
| `ICO-08` | Feijão 5kg *(Atacadão)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, saco de feijão 5kg. | Game-icons.net (`coffee-beans` adaptado), OpenGameArt: *"beans bag icon"* | `res://assets/icons/items/icon_beans_5kg.png` | `[ ]` | |
| `ICO-09` | Fardo / Pacote de Velas *(Atacadão)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, pacote de velas brancas. | Game-icons.net (`candles`), OpenGameArt: *"candles pack icon"* | `res://assets/icons/items/icon_candles_pack.png` | `[ ]` | |
| `ICO-10` | Enlatados em Atacado *(Atacadão)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, latas empilhadas de conserva. | Game-icons.net (`canned-fish` / `tin-can`), OpenGameArt: *"canned food icon"* | `res://assets/icons/items/icon_canned_food.png` | `[ ]` | |
| `ICO-11` | Alimentos Perecíveis *(Atacadão/Mercadinho)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, bandeja de frios/carne/leite (vai na geladeira). | Game-icons.net (`meat`, `milk-carton`), OpenGameArt: *"fresh food perishable icon"* | `res://assets/icons/items/icon_perishable_food.png` | `[ ]` | |
| `ICO-12` | Botijão P13 Reserva *(Disk-Gás)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, silhueta de botijão de gás doméstico. | Game-icons.net (`gas-stove` / `propane`), OpenGameArt: *"gas cylinder tank icon"* | `res://assets/icons/items/icon_gas_p13.png` | `[ ]` | |
| `ICO-13` | Garrafão de Água 20L *(Disk-Gás)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, galão grande azul de 20L. | Game-icons.net (`water-gallon`), OpenGameArt: *"water jug 20l icon"* | `res://assets/icons/items/icon_water_jug_20l.png` | `[ ]` | |
| `ICO-14` | Mangueira e Regulador de Gás *(Disk-Gás)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, válvula reguladora + mangueira de gás. | Game-icons.net (`valve`), OpenGameArt: *"gas hose regulator valve icon"* | `res://assets/icons/items/icon_gas_regulator.png` | `[ ]` | |
| `ICO-15` | Pastilhas de Cloro *(Drogaria)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, cartela de comprimidos com gota d'água. | Game-icons.net (`pill-drop`), OpenGameArt: *"water purification tablets icon"* | `res://assets/icons/items/icon_chlorine_tablets.png` | `[ ]` | |
| `ICO-16` | Calmantes *(Drogaria)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, frasco/caixa de remédio calmante. | Game-icons.net (`medicine-pills`), OpenGameArt: *"sedative pill bottle icon"* | `res://assets/icons/items/icon_sedatives.png` | `[ ]` | |
| `ICO-17` | Curativos *(Drogaria)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, bandagem/curativo adesivo. | Game-icons.net (`bandage-roll` / `sticking-plaster`), Kenney: *"bandages first aid icon"* | `res://assets/icons/items/icon_bandages.png` | `[ ]` | |
| `ICO-18` | Balde Plástico 15L *(Casa do Campo)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, balde com alça. | Game-icons.net (`empty-metal-bucket`), OpenGameArt: *"plastic bucket icon"* | `res://assets/icons/items/icon_bucket_15l.png` | `[ ]` | |
| `ICO-19` | Lona Preta Reforçada *(Casa do Campo)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, rolo de lona plástica escura. | Game-icons.net (`rolled-cloth`), OpenGameArt: *"tarp sheet roll icon"* | `res://assets/icons/items/icon_black_tarp.png` | `[ ]` | |
| `ICO-20` | Fita Isolante *(Casa do Campo)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, rolo de fita isolante preta. | Game-icons.net (`duct-tape`), OpenGameArt: *"electrical tape roll icon"* | `res://assets/icons/items/icon_electrical_tape.png` | `[ ]` | |
| `ICO-21` | Lanterna Tática *(Casa do Campo)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, lanterna de mão. | Game-icons.net (`flashlight`), Kenney: *"flashlight icon"* | `res://assets/icons/items/icon_flashlight.png` | `[ ]` | |
| `ICO-22` | Celular *(Bolso Inicial)* | `MUST` | `.png` transparente, `128x128` ou `256x256`, smartphone com alerta/tela. | Game-icons.net (`smartphone`), Kenney: *"smartphone icon"* | `res://assets/icons/items/icon_smartphone.png` | `[ ]` | |
| `ICO-23` | Canivete *(Bolso Inicial)* | `SHOULD` | `.png` transparente, `128x128` ou `256x256`, canivete dobrável. | Game-icons.net (`swiss-army-knife`), OpenGameArt: *"pocket knife icon"* | `res://assets/icons/items/icon_pocket_knife.png` | `[ ]` | |
| `ICO-24` | Refeição Pronta / Café Quente *(Receitas)* | `SHOULD` | `.png` transparente, `128x128` ou `256x256`, prato quente ou caneca fumegante. | Game-icons.net (`hot-meal`, `coffee-mug`): *"hot meal cup icon"* | `res://assets/icons/items/icon_cooked_meal.png` | `[ ]` | |
| `ICO-25` | Vital — Sede | `MUST` | `.png` transparente, `128x128`, ícone minimalista de gota d'água (branco para `modulate` no HUD). | Game-icons.net (`water-drop`), Kenney (`Game Icons`): *"water drop hud icon"* | `res://assets/icons/vitals/icon_vital_thirst.png` | `[ ]` | |
| `ICO-26` | Vital — Fome | `MUST` | `.png` transparente, `128x128`, ícone de garfo/faca ou prato (branco para `modulate`). | Game-icons.net (`fork-knife-spoon`), Kenney: *"hunger food hud icon"* | `res://assets/icons/vitals/icon_vital_hunger.png` | `[ ]` | |
| `ICO-27` | Vital — Temperatura | `MUST` | `.png` transparente, `128x128`, ícone de termômetro (branco para `modulate`). | Game-icons.net (`thermometer-scale`), Kenney: *"temperature thermometer icon"* | `res://assets/icons/vitals/icon_vital_temp.png` | `[ ]` | |
| `ICO-28` | Vital — Fadiga | `MUST` | `.png` transparente, `128x128`, ícone de olho/sono/energia (branco para `modulate`). | Game-icons.net (`sleepy` / `moon`), Kenney: *"fatigue sleep hud icon"* | `res://assets/icons/vitals/icon_vital_fatigue.png` | `[ ]` | |
| `ICO-29` | Vital — Estresse / Pânico | `MUST` | `.png` transparente, `128x128`, ícone de mente/pulso agitado (branco para `modulate`). | Game-icons.net (`brain` / `heartbeat`), Kenney: *"stress sanity hud icon"* | `res://assets/icons/vitals/icon_vital_stress.png` | `[ ]` | |
| `ICO-30` | Status — Ferimento Leve | `MUST` | `.png` transparente, `128x128`, ícone de alerta de corte/curativo para badge no HUD. | Game-icons.net (`bleeding-wound` / `first-aid-kit`), Kenney: *"injury status icon"* | `res://assets/icons/vitals/icon_status_injury.png` | `[ ]` | |
| `ICO-31` | Textura Prancheta / Painel Automotivo | `MUST` | `.png`, `1024x1024` (ou `9-slice`), textura diegética de prancheta de bordo/painel de carro para `CarExpeditionMenu`. | Kenney (`UI Pack`), OpenGameArt, Textures.com CC0: *"clipboard paper texture ui"*, *"car dashboard panel ui"* | `res://assets/icons/ui/car_dashboard_clipboard.png` | `[ ]` | |
| `ICO-32` | Textura Papel / Aviso Defesa Civil | `SHOULD` | `.png`, `512x512` ou `1024x1024`, folha de papel levemente envelhecida para `DiegeticDocumentViewer`. | OpenGameArt, Poly Haven CC0: *"aged paper note texture ui"* | `res://assets/icons/ui/diegetic_paper_note.png` | `[ ]` | |
| `ICO-33` | Textura Dial / Grade do Rádio | `COULD` | `.png` transparente, `512x256`, mostrador analógico AM/FM para `RadioTunerUI`. | OpenGameArt, Kenney (`UI Pack`): *"retro radio dial frequency ui"* | `res://assets/icons/ui/radio_dial_panel.png` | `[ ]` | |

---

### D. Fontes Multi-Alfabeto (`T1.H2`)

> **Atenção Técnica:** Em Godot 4.6, manter `TextServerAdvanced` (ICU + HarfBuzz) ativo. Jamais baixar versões "subset" sem tabelas `GSUB`/`GPOS` para Devanagari ou Árabe.

| ID | Asset | Prioridade | Especificação Técnica | Termos de Busca & Fontes Sugeridas | Caminho Exato de Destino | Status | Licença / Crédito |
| :--- | :--- | :---: | :--- | :--- | :--- | :---: | :--- |
| `FNT-01` | Fonte Primária Estilizada — Latim (`pt_BR`, `en`, `es`) | `MUST` | `.ttf`/`.otf` (`Regular` + `Bold`), cobertura completa Latin Extended (`ç, ã, õ, ñ, ¿, ¡`), alta legibilidade em UI Hi-DPI. | Google Fonts (`OFL`): *IBM Plex Sans* / *IBM Plex Mono*, *Space Grotesk*, *Atkinson Hyperlegible*, ou *PT Sans*. | `res://assets/fonts/primary_latin_regular.ttf` *(e `primary_latin_bold.ttf`)* | `[ ]` | |
| `FNT-02` | Fallback Cirílico (`ru`) — Noto Sans | `SHOULD` | `.ttf` estático (`Regular`), bloco Unicode Cyrillic completo (`U+0400–U+04FF`). | Google Fonts (`OFL`): *Noto Sans* (Static TTF com suporte Cyrillic) ou *PT Sans*. | `res://assets/fonts/fallback_cyrillic_notosans.ttf` | `[ ]` | |
| `FNT-03` | Fallback Devanagari / Hindi (`hi`) — Noto Sans Devanagari | `SHOULD` | `.ttf` estático (`Regular`) **com tabelas OpenType `GSUB`/`GPOS` completas** (preserva *shirorekha* e *matras*). | Google Fonts (`OFL`): *Noto Sans Devanagari* (baixar pacote oficial completo do repositório `notofonts`). | `res://assets/fonts/fallback_devanagari_notosans.ttf` | `[ ]` | |
| `FNT-04` | Fallback CJK (`ja`, `zh_CN`) — Noto Sans CJK / DotGothic16 | `SHOULD` | `.otf` ou `.ttf` cobrindo Hiragana, Katakana e Kanji/Hanzi comuns (sem *tofu*). | Google Fonts (`OFL`): *Noto Sans JP* + *Noto Sans SC* (ou *Noto Sans CJK*) ou *DotGothic16* (estética retrô). | `res://assets/fonts/fallback_cjk_notosans.otf` | `[ ]` | |
| `FNT-05` | Fallback Árabe / RTL (`ar`) — Noto Sans Arabic | `SHOULD` | `.ttf` estático (`Regular`) com ligaduras contextuais e suporte RTL completo. | Google Fonts (`OFL`): *Noto Sans Arabic*. | `res://assets/fonts/fallback_arabic_notosans.ttf` | `[ ]` | |

---

### E. Áudio, SFX & Rádio

| ID | Asset | Prioridade | Especificação Técnica | Termos de Busca & Fontes Sugeridas | Caminho Exato de Destino | Status | Licença / Crédito |
| :--- | :--- | :---: | :--- | :--- | :--- | :---: | :--- |
| `AUD-01` | Alarme SMS Defesa Civil | `MUST` | `.wav`, 44.1kHz, estéreo, 3–5s, tom estridente estilo alerta emergencial Cell Broadcast (D0 07:00 e D1 01:00). | Freesound (`CC0`/`CC-BY`), Pixabay: *"emergency alert phone alarm"*, *"eas cell broadcast tone"* | `res://assets/audio/sfx/sms_civil_defense_alarm.wav` | `[ ]` | |
| `AUD-02` | Sirenes Distantes | `MUST` | `.ogg`, 44.1kHz, 10–20s, eco distante de sirene civil/policial na rodovia (D1 01:00 e D4 01:00). | Freesound (`CC0`/`CC-BY`), Sonniss GDC: *"distant emergency siren night"*, *"air raid civil defense siren distant"* | `res://assets/audio/ambience/distant_sirens.ogg` | `[ ]` | |
| `AUD-03` | Motor & Rodagem de Carro (Expedição) | `MUST` | `.ogg`, 44.1kHz, 4–6s, ignição + aceleração breve/rodagem para transição de viagem no D0. | Freesound (`CC0`/`CC-BY`), Kenney: *"car engine start drive away"* | `res://assets/audio/sfx/car_trip_vignette.ogg` | `[ ]` | |
| `AUD-04` | Chuva Fraca / Garoa (Loop) | `MUST` | `.ogg`, 44.1kHz, 20–40s, *seamless loop*, chuva leve em telhado/janela. | Freesound (`CC0`/`CC-BY`), OpenGameArt: *"light rain window loop seamless"* | `res://assets/audio/ambience/rain_light_loop.ogg` | `[ ]` | |
| `AUD-05` | Chuva Torrencial (Loop) | `MUST` | `.ogg`, 44.1kHz, 20–40s, *seamless loop*, tempestade intensa (D2 08:00+). | Freesound (`CC0`/`CC-BY`): *"heavy rain storm roof loop seamless"* | `res://assets/audio/ambience/rain_heavy_loop.ogg` | `[ ]` | |
| `AUD-06` | Vendaval & Janelas Chacoalhando (Loop) | `MUST` | `.ogg`, 44.1kHz, 15–30s, *seamless loop*, rajadas fortes + vibração de janela (D1 22:00+). | Freesound (`CC0`/`CC-BY`): *"strong wind howling window rattle loop"* | `res://assets/audio/ambience/wind_storm_rattling_loop.ogg` | `[ ]` | |
| `AUD-07` | Trovões (3 Variações) | `SHOULD` | `.wav`, 44.1kHz, 3–6s cada, 3 variações (`_01` a `_03`) entre ribombar distante e raio próximo. | Freesound (`CC0`/`CC-BY`): *"thunder crack rumble"* | `res://assets/audio/sfx/thunder_01.wav` *(+ `_02.wav`, `_03.wav`)* | `[ ]` | |
| `AUD-08` | Estática de Rádio AM/FM (Loop) | `MUST` | `.ogg`, 44.1kHz, 10–20s, *seamless loop*, ruído branco/chiado de sintonia de rádio portátil. | Freesound (`CC0`/`CC-BY`): *"radio static white noise tuning loop"* | `res://assets/audio/radio/radio_static_loop.ogg` | `[ ]` | |
| `AUD-09` | Transmissões / Vinhetas Defesa Civil (3–4 faixas PT-BR) | `SHOULD` | `.ogg`, 44.1kHz, 10–25s cada, locução atmosférica em PT-BR com filtro passa-banda/estática (D0 Alerta, D1 Bloqueio, D2 Truncado H39, D4 Final H72 — sincronizadas com legendas i18n). | Gravação própria (Humano/PO) + filtro rádio (Audacity High-Pass 400Hz / Low-Pass 3kHz) ou síntese PT-BR curada. | `res://assets/audio/radio/civil_defense_broadcast_01.ogg` *(a `_04.ogg`)* | `[ ]` | |
| `AUD-10` | Faixa Musical Suave no Rádio (Loop) | `SHOULD` | `.ogg`, 44.1kHz, 45–90s, *seamless loop*, violão/piano calmo lo-fi para estação musical (`-5%/h` estresse). | Free Music Archive (`CC0`/`CC-BY`), Incompetech, OpenGameArt: *"calm acoustic guitar piano ambient loop"* | `res://assets/audio/radio/radio_soft_music_loop.ogg` | `[ ]` | |
| `AUD-11` | Batidas na Porta da Varanda | `SHOULD` | `.wav`, 44.1kHz, mono, 2–4s, batidas firmes e tensas em madeira/vidro (D3 07:00 e alucinações). | Freesound (`CC0`/`CC-BY`): *"urgent wooden door knock night"* | `res://assets/audio/sfx/veranda_door_knocks.wav` | `[ ]` | |
| `AUD-12` | Fósforo Riscando & Chama do Fogão | `MUST` | `.wav`, 44.1kHz, mono, 1–3s, fósforo acendendo + ignição do gás do fogão P13. | Freesound (`CC0`/`CC-BY`): *"match strike light"*, *"gas stove ignition"* | `res://assets/audio/sfx/match_stove_ignite.wav` | `[ ]` | |
| `AUD-13` | Água Enchendo, Pingando & Filtrando | `MUST` | `.wav`, 44.1kHz, mono, 1–4s (3 arquivos curtos: água enchendo balde, gotejo do filtro de barro, pingo de goteira no balde). | Freesound (`CC0`/`CC-BY`): *"water pouring bucket"*, *"water drop drip bucket"* | `res://assets/audio/sfx/water_pour_drip.wav` *(+ `water_filter_drip.wav`, `roof_leak_drip.wav`)* | `[ ]` | |
| `AUD-14` | Porta da Geladeira | `SHOULD` | `.wav`, 44.1kHz, mono, 0.5–1.5s, som de sucção da borracha abrindo/fechando (`-8%` frio). | Freesound (`CC0`/`CC-BY`): *"refrigerator door open close"* | `res://assets/audio/sfx/fridge_door.wav` | `[ ]` | |
| `AUD-15` | Passos (Piso Frio & Quintal) | `MUST` | `.wav`, 44.1kHz, mono, 0.2–0.5s, passos curtos secos em cerâmica interna e terra/poça no quintal. | Kenney (`Impact Sounds`), Freesound (`CC0`): *"footstep tile indoors"*, *"footstep dirt wet"* | `res://assets/audio/sfx/footstep_tile_01.wav` *(+ `footstep_yard_01.wav`)* | `[ ]` | |
| `AUD-16` | Cliques & Feedback de UI | `MUST` | `.wav`, 44.1kHz, estéreo, 0.1–0.3s, cliques táteis discretos (`ui_click`, `ui_confirm`, `ui_error`). | Kenney (`Interface Sounds` CC0), Freesound: *"ui click tactile minimal"* | `res://assets/audio/ui/ui_click.wav` *(+ `ui_confirm.wav`, `ui_error.wav`)* | `[ ]` | |
| `AUD-17` | Vazamento de Gás (Chiado Loop) | `COULD` | `.ogg`, 44.1kHz, mono, 5–10s, *seamless loop* sutil de vazamento no regulador P13. | Freesound (`CC0`/`CC-BY`): *"gas leak hiss loop"* | `res://assets/audio/sfx/gas_leak_hiss_loop.ogg` | `[ ]` | |

---

## 4. Guia Rápido de Entrega para o Humano/PO (`T1.H1` & `T1.H2`)

1. **Priorize os itens `[MUST]` primeiro:** Os agentes das Etapas 2 e 3 **não dependem** desta etapa (trabalham em paralelo com greyboxes e placeholders). Assim que todos os `[MUST]` estiverem depositados, a **Etapa 4** (Asset Pass) pode iniciar imediatamente.
2. **Mantenha os nomes e caminhos exatos:** Renomeie cada arquivo baixado para bater exatamente com a coluna **`Caminho Exato de Destino`** (ex.: `res://assets/models/props/clay_water_filter.glb`). Isso permite que os agentes `T4.1a`, `T4.1b`, `T4.2`, `T4.3` e `T4.4` integrem tudo em paralelo sem quebrar referências.
3. **Como atualizar este manifesto:**
   * Troque `[ ]` por `[x]` na coluna **Status** assim que o arquivo estiver na pasta correta.
   * Preencha a coluna **Licença / Crédito** no formato:
     * Para `CC0` / `OFL`: `CC0 — Kenney (kenney.nl)` ou `OFL — Google Fonts`.
     * Para `CC-BY 4.0`: `CC-BY 4.0 — "Nome do Asset" por Autor (URL)`.
   * Caso substitua algum item por uma variante alternativa (ex.: 2 arquivos separados ou formato ligeiramente diferente), anote entre parênteses na própria linha da coluna **Licença / Crédito**.
4. **Checklist rápido antes de concluir `T1.H1` / `T1.H2`:**
   * Todos os `.glb` abrem sem erro e estão em escala métrica aproximada (`1u = 1m`).
   * Nenhum arquivo utiliza licença `NC` (Non-Commercial) ou `ND` (NoDerivatives).
   * `Noto Sans Devanagari` e `Noto Sans Arabic` são `.ttf` completos (com tabelas `GSUB`/`GPOS`).
   * Loops de chuva, vento, rádio e música estão em `.ogg` (`44.1 kHz`) sem estalo no corte do loop.
