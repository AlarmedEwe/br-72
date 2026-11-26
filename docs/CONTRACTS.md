# Contratos Arquiteturais & IDs Canônicos — *72 Horas* (`BR 72`)

* **Versão:** 1.0 (Congelado na Etapa 0 — `T0.2`)
* **Engine:** Godot 4.6 (`GL Compatibility`, `Jolt Physics`, `TextServerAdvanced` / `ICU`)
* **Público-alvo:** Todos os agentes paralelos das Etapas 2, 3, 4 e 5.

> **Regra de Ouro:** Não renomeie sinais, métodos públicos, `room_id`, `store_id`, `item_id` ou prefixos `i18n` definidos neste documento. Toda comunicação entre trilhas paralelas deve respeitar exatamente estas assinaturas.

---

## 1. Configuração Global (`project.godot`)

### 1.1 InputMap
| Ação (`InputMap`) | Entrada Padrão | Uso Canônico |
| :--- | :--- | :--- |
| `move_interact` | Mouse Esquerdo (LMB) | Mover jogador no piso (`NavigationAgent3D`) ou interagir com `Interactable3D` (abre `RadialMenu`). |
| `cancel_close` | Mouse Direito (RMB) | Cancelar movimentação ou fechar menus/overlays abertos (`UIManager.close_active_menu()`). |
| `pause_status` | Barra de Espaço (`Space`) | Alternar Pausa / Tela de Status (`GameManager.toggle_pause()`). |

### 1.2 Camadas de Física 3D (`Jolt Physics`)
| Camada | Nome | Uso |
| :---: | :--- | :--- |
| `1` | `World` | Piso, paredes, mobília estática, portão e malha de colisão do ambiente. |
| `2` | `Player` | `CharacterBody3D` do protagonista. |
| `3` | `Interactable` | `Area3D`/`StaticBody3D` clicáveis (`Interactable3D`) para raycast do mouse. |
| `4` | `HazardZone` | Zonas de perigo/clima (goteira da sala, chuva no quintal, área alagada do lago). |

### 1.3 Renderização & i18n
* **Mundo 3D:** `SubViewport (640x360)` dentro de `SubViewportContainer (stretch = true, texture_filter = Nearest)`.
* **Camada de UI:** `CanvasLayer` externa ao `SubViewport`, renderizada na resolução nativa da janela.
* **Text Shaping:** `internationalization/rendering/text_driver="ICU"` (`TextServerAdvanced` ativo para Devanagari/Hindi e Árabe).
* **Regras Obrigatórias de UI:**
  * Nenhum texto literal hardcoded (sempre `tr("CHAVE")` + `.format({...})`).
  * Todo `Label` / `RichTextLabel`: `autowrap_mode = TextServer.AUTOWRAP_WORD_SMART`.
  * Raiz e listas: `layout_direction = Control.LAYOUT_DIRECTION_LOCALE`.
  * Containers elásticos (`MarginContainer`, `VBoxContainer`, `HBoxContainer`) sem tamanhos fixos (+35% largura, +35–40% altura/padding).

---

## 2. Contratos dos 7 Autoloads (`res://scripts/autoloads/*.gd`)

Ordem de registro em `project.godot`:
1. `LocalizationManager`
2. `GameManager`
3. `TimeManager`
4. `EventManager`
5. `ShoppingManager`
6. `UIManager`
7. `AudioManager`

### 2.1 `LocalizationManager` (`res://scripts/autoloads/localization_manager.gd`)
* **Constantes:** `SUPPORTED_LOCALES = ["pt_BR", "en", "es"]`, `DEFAULT_LOCALE = "pt_BR"`, `RTL_LOCALES = ["ar", "he", "fa", "ur"]`.
* **Sinais:**
  * `locale_changed(new_locale: String)`
* **Métodos Públicos:**
  * `set_locale(locale_code: String) -> void`
  * `get_locale() -> String`
  * `is_rtl_locale(locale_code: String = "") -> bool`
  * `format_currency(amount_brl: float) -> String`
  * `format_weight_kg(weight_kg: float) -> String`
  * `format_liters(liters: float) -> String`
  * `format_duration_minutes(total_minutes: int) -> String`

### 2.2 `GameManager` (`res://scripts/autoloads/game_manager.gd`)
* **Enum:** `enum GamePhase { PHASE_D0_SHOPPING, PHASE_72H_SURVIVAL, GAME_OVER, VICTORY_DEMO }`
* **Propriedades:** `current_phase: GamePhase`, `is_game_over: bool`, `is_victory: bool`, `is_paused: bool`, `game_over_cause_key: String`.
* **Sinais:**
  * `phase_changed(new_phase: GamePhase)`
  * `game_paused_changed(is_paused: bool)`
  * `game_over_triggered(cause_key: String)`
  * `victory_triggered()`
  * `session_reset()`
* **Métodos Públicos:**
  * `start_new_game() -> void`
  * `set_phase(new_phase: GamePhase) -> void`
  * `set_paused(paused: bool) -> void`
  * `toggle_pause() -> void`
  * `trigger_game_over(cause_key: String) -> void`
  * `trigger_victory() -> void`
  * `is_simulation_active() -> bool`

### 2.3 `TimeManager` (`res://scripts/autoloads/time_manager.gd`)
* **Constantes:**
  * `REAL_SECONDS_PER_GAME_HOUR = 25.0`
  * `D0_START_HOUR = 7` (D0 07:00)
  * `CRISIS_TRIGGER_HOUR = 25` (D1 01:00)
  * `TOTAL_GAME_HOURS = 97` (D4 01:00)
  * `SCALE_NORMAL = 1.0`, `SCALE_REST_SOFA = 4.0`, `SCALE_SLEEP_BED = 8.0`
* **Propriedades:** `elapsed_virtual_minutes: float`, `time_scale: float`, `is_d0: bool`, `last_emitted_hour: int`.
* **Sinais:**
  * `minute_passed(total_minutes: int)`
  * `hour_passed(total_hours: int, display_time: String)`
  * `day_phase_changed(is_d0: bool)`
  * `crisis_started()`
  * `time_scale_changed(new_scale: float)`
* **Métodos Públicos:**
  * `reset_clock() -> void`
  * `set_time_scale(new_scale: float) -> void`
  * `advance_minutes_instant(minutes: int) -> void`
  * `get_total_hours() -> int`
  * `get_current_hour_of_day() -> int`
  * `get_current_minute_of_hour() -> int`
  * `get_isolation_hours_elapsed() -> float`
  * `get_formatted_clock() -> String`

### 2.4 `EventManager` (`res://scripts/autoloads/event_manager.gd`)
* **Constantes de Clima:** `WEATHER_CLEAR = "clear"`, `WEATHER_WINDSTORM = "windstorm"`, `WEATHER_TORRENTIAL_RAIN = "torrential_rain"`.
* **18 IDs Canônicos de Eventos (Seção 7 do GDD):**
  1. `D0_0700_WAKE_UP_ALERT` (D0 07:00)
  2. `D0_0800_LOCAL_STORES_OPEN` (D0 08:00)
  3. `D0_0830_GAS_STORE_OPEN` (D0 08:30)
  4. `D0_1630_HARDWARE_STORE_CLOSE` (D0 16:30)
  5. `D0_1700_GAS_STORE_CLOSE` (D0 17:00)
  6. `D0_1900_MARKET_CLOSE` (D0 19:00)
  7. `D0_2000_PHARMACY_CLOSE` (D0 20:00)
  8. `D0_2100_ALL_STORES_CLOSE` (D0 21:00)
  9. `D1_0100_CRISIS_LOCKDOWN` (D1 01:00 / H00)
  10. `D1_1000_POWER_OUTAGE` (D1 10:00 / H09)
  11. `D1_1400_WATER_CUTOFF` (D1 14:00 / H13)
  12. `D1_2200_SEVERE_WINDSTORM` (D1 22:00 / H21)
  13. `D2_0800_TORRENTIAL_RAIN` (D2 08:00 / H31)
  14. `D2_1600_TRUNCATED_RADIO` (D2 16:00 / H39)
  15. `D2_2300_LAKE_OVERFLOW` (D2 23:00 / H46)
  16. `D3_0700_VERANDA_KNOCKING` (D3 07:00 / H54)
  17. `D3_1800_LIVING_ROOM_LEAK` (D3 18:00 / H65)
  18. `D4_0100_SEVENTY_TWO_HOURS_END` (D4 01:00 / H72)
* **Propriedades:** `is_power_online: bool`, `is_water_grid_online: bool`, `current_weather: String`, `triggered_events: Array[String]`.
* **Sinais:**
  * `event_triggered(event_id: String, payload: Dictionary)`
  * `power_grid_changed(is_online: bool)`
  * `water_grid_changed(is_online: bool)`
  * `weather_changed(weather_state: String)`
  * `lake_overflow_started()`
  * `veranda_knocking_triggered()`
  * `ceiling_leak_triggered(room_id: String)`
* **Métodos Públicos:**
  * `reset_events() -> void`
  * `has_event_triggered(event_id: String) -> bool`
  * `check_events_up_to_minutes(total_virtual_minutes: float) -> void`

### 2.5 `ShoppingManager` (`res://scripts/autoloads/shopping_manager.gd`)
* **Constante:** `INITIAL_BALANCE_BRL = 650.0`.
* **Propriedades:** `balance_brl: float`, `car_cargo: CarCargo`, `stores: Array[StoreData]`.
* **Sinais:**
  * `balance_changed(new_balance_brl: float)`
  * `cargo_updated(cargo: CarCargo)`
  * `expedition_started(store_id: String, total_minutes: int)`
  * `expedition_completed(store_id: String, items_bought: Array[ItemData], total_cost_brl: float, total_minutes: int)`
  * `purchase_rejected(reason_key: String)`
* **Métodos Públicos:**
  * `reset_economy() -> void`
  * `load_stores() -> void`
  * `get_store_by_id(store_id: String) -> StoreData`
  * `is_store_open_now(store: StoreData) -> bool`
  * `calculate_expedition_minutes(store: StoreData, cart_items: Array[StoreItem]) -> int`
  * `calculate_cart_cost(cart_items: Array[StoreItem]) -> float`
  * `calculate_cart_weight(cart_items: Array[StoreItem]) -> float`
  * `can_confirm_expedition(store: StoreData, cart_items: Array[StoreItem]) -> Dictionary` *(retorna `{"ok": bool, "reason_key": String}`)*
  * `confirm_expedition(store: StoreData, cart_items: Array[StoreItem]) -> bool`
  * `take_item_from_trunk(item: ItemData) -> bool`

### 2.6 `UIManager` (`res://scripts/autoloads/ui_manager.gd`)
* **Propriedades:** `active_overlay: String`.
* **Sinais:**
  * `dialog_requested(localized_text: String)`
  * `subtitle_requested(subtitle_key: String, duration_sec: float)`
  * `notification_requested(title_key: String, body_key: String, urgency: String)`
  * `car_expedition_menu_requested()`
  * `storage_transfer_requested(container_id: String, container_title_key: String, container_items: Array, metadata: Dictionary)`
  * `radial_menu_requested(screen_pos: Vector2, actions: Array[Dictionary])`
  * `radio_tuner_requested()`
  * `document_viewer_requested(title_key: String, body_key: String)`
  * `expedition_transition_requested(duration_sec: float)`
  * `active_overlay_changed(overlay_name: String)`
  * `all_menus_closed()`
* **Métodos Públicos:**
  * `show_dialog(localized_text: String) -> void`
  * `show_subtitle(subtitle_key: String, duration_sec: float = 4.0) -> void`
  * `show_notification(title_key: String, body_key: String, urgency: String = "normal") -> void`
  * `open_car_expedition_menu() -> void`
  * `open_storage_transfer(container_id: String, container_title_key: String, container_items: Array, metadata: Dictionary = {}) -> void`
  * `open_radial_menu(screen_pos: Vector2, actions: Array[Dictionary]) -> void`
  * `open_radio_tuner() -> void`
  * `open_document_viewer(title_key: String, body_key: String) -> void`
  * `play_expedition_transition(duration_sec: float = 1.5) -> void`
  * `close_active_menu() -> void`
  * `is_any_menu_open() -> bool`

### 2.7 `AudioManager` (`res://scripts/autoloads/audio_manager.gd`)
* **Constantes de Buses:** `BUS_MASTER = &"Master"`, `BUS_AMBIENCE = &"Ambience"`, `BUS_SFX = &"SFX"`, `BUS_RADIO = &"Radio"`, `BUS_UI = &"UI"`.
* **Sinais:**
  * `subtitle_emitted(subtitle_key: String, duration_sec: float)`
  * `ambience_changed(ambience_id: String, intensity: float)`
  * `radio_broadcast_started(broadcast_id: String, subtitle_key: String)`
  * `radio_broadcast_finished(broadcast_id: String)`
* **Métodos Públicos:**
  * `play_sfx(sfx_id: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void`
  * `play_ui_sfx(sfx_id: String, volume_db: float = 0.0) -> void`
  * `set_ambience(ambience_id: String, intensity: float = 1.0, fade_sec: float = 1.5) -> void`
  * `stop_ambience(fade_sec: float = 1.0) -> void`
  * `play_radio_broadcast(broadcast_id: String, subtitle_key: String, duration_sec: float = 5.0) -> void`
  * `set_radio_static(active: bool, intensity: float = 0.5) -> void`
  * `stop_radio() -> void`
  * `set_bus_volume_linear(bus_name: StringName, linear_volume: float) -> void`
  * `get_bus_volume_linear(bus_name: StringName) -> float`

---

## 3. Os 5 `Resource` Tipados (`res://scripts/resources/*.gd`)

### 3.1 `ItemData` (`item_data.gd`)
* Campos: `id: String`, `name_key: String`, `desc_key: String`, `icon: Texture2D`, `is_heavy: bool`, `is_perishable: bool`, `is_dry_food: bool`, `hunger_restore: float`, `thirst_restore: float`, `temp_restore: float`, `fatigue_restore: float`, `stress_relief: float`, `max_durability: float`, `special_tag: String`.
* Métodos: `get_localized_name() -> String`, `get_localized_desc() -> String`.

#### Valores Canônicos de `ItemData.special_tag`
| `special_tag` | Semântica Mecânica |
| :--- | :--- |
| `""` | Item consumível ou comum sem tag especial. |
| `"CURES_INJURY"` | Remove estado `is_injured` (Ferimento Leve) e aplica alívio de estresse (`-5%`). |
| `"REPAIRS_GAS_REGULATOR"` | Repara vazamento no regulador do botijão P13 (`GasStoveSystem`). |
| `"PURIFIES_WATER"` | Purifica `DIRTY_WATER` → `CLEAN_WATER` em um `ContainerData` (pastilhas de cloro). |
| `"SEALS_LEAK"` | Veda permanentemente goteira no teto da sala (lona preta reforçada). |
| `"INSULATING_TAPE"` | Fita isolante usada em conjunto com lona ou reparos domésticos. |
| `"GAS_CYLINDER"` | Botijão de gás P13 reserva (28 kg) para troca no `GasStoveSystem`. |
| `"MATCHES"` | Fósforos exigidos para acender fogão ou velas. |
| `"CANDLE"` | Vela doméstica (queima 4h in-game no `LightingAndBatterySystem`). |
| `"FLASHLIGHT"` | Lanterna tática (ativa iluminação móvel por bateria). |
| `"BATTERY_AA"` | Pilha AA para recarregar Lanterna Tática ou Rádio a Pilha. |
| `"CONTAINER_BUCKET"` | Balde plástico 15L (instancia/representa `ContainerData`). |
| `"CONTAINER_GALLON_20L"` | Garrafão de água mineral 20L (`ContainerData` pré-cheio com `CLEAN_WATER`). |
| `"CALMING_MEDS"` | Calmantes farmacêuticos (`-40%` estresse instantâneo). |
| `"PHONE"` | Smartphone do protagonista (recebe SMS no D0; sem sinal D1; bateria zera H18). |
| `"POCKET_KNIFE"` | Canivete utilitário de bolso. |

### 3.2 `StoreItem` (`store_item.gd`)
* Campos: `item_data: ItemData`, `price_brl: float`, `search_and_queue_time_minutes: int`, `weight_kg: float`.

### 3.3 `StoreData` (`store_data.gd`)
* Campos: `store_id: String`, `store_name_key: String`, `open_hour: int`, `open_minute: int`, `close_hour: int`, `close_minute: int`, `travel_time_minutes: int`, `catalog: Array[StoreItem]`.
* Métodos: `get_localized_name() -> String`, `is_open_at(hour: int, minute: int) -> bool`.

### 3.4 `CarCargo` (`car_cargo.gd`)
* Constante: `MAX_WEIGHT_KG = 100.0`.
* Campos: `current_weight_kg: float`, `stored_items: Array[ItemData]`.
* Métodos: `can_add(weight: float) -> bool`, `add_item(item: ItemData, weight: float) -> bool`, `remove_item(item: ItemData, weight: float = -1.0) -> bool`, `clear() -> void`, `get_remaining_capacity_kg() -> float`.

### 3.5 `ContainerData` (`container_data.gd`)
* Enum: `enum LiquidType { EMPTY, CLEAN_WATER, DIRTY_WATER, BOILED_WATER }`.
* Campos: `container_id: String`, `name_key: String`, `capacity_liters: float`, `current_liters: float`, `liquid_type: LiquidType`, `is_heavy: bool`.
* Métodos: `get_localized_name() -> String`, `is_full() -> bool`, `is_potable() -> bool`, `add_liquid(liters: float, type: LiquidType) -> float`, `drain_liquid(liters: float) -> float`.

---

## 4. Contratos de Interface dos Sistemas da Etapa 2 (`res://scripts/systems/*.gd`)

Estes nós serão instanciados na cena principal (`Main.tscn`) na Etapa 5 e também testados isoladamente na Etapa 5 (`tests/`). Cada sistema deve declarar `class_name` correspondente ao nome abaixo e herdar de `Node`.

### 4.1 `SurvivalVitals` (`scripts/systems/survival_vitals.gd`)
* **Propriedades:** `thirst: float` (100.0), `hunger: float` (100.0), `temperature: float` (100.0), `fatigue: float` (100.0), `stress: float` (0.0), `is_injured: bool` (false), `is_wet: bool` (false), `is_carrying_heavy: bool` (false).
* **Sinais:**
  * `vitals_changed(thirst: float, hunger: float, temperature: float, fatigue: float, stress: float)`
  * `injury_state_changed(is_injured: bool)`
  * `critical_status_changed(status_name: String, is_active: bool)` *(valores: `"thirst_blur"`, `"hunger_weak"`, `"cold_shiver"`, `"fatigue_blackout"`, `"stress_panic"`)*
  * `micro_blackout_triggered(duration_sec: float)`
* **Métodos Públicos:**
  * `reset_vitals() -> void`
  * `consume_item(item: ItemData) -> void`
  * `apply_stress_delta(delta: float, source_id: String = "") -> void`
  * `apply_injury() -> void`
  * `cure_injury() -> void`
  * `set_wet(wet: bool) -> void`
  * `set_carrying_heavy(carrying: bool) -> void`
  * `get_movement_speed_multiplier() -> float`
  * `can_sprint() -> bool`

### 4.2 `StressModifiers` (`scripts/systems/stress_modifiers.gd`)
* **Sinais:**
  * `stress_modifier_applied(source_id: String, delta: float)`
* **Métodos Públicos:**
  * `set_current_room(room_id: String) -> void`
  * `bind_systems(vitals: SurvivalVitals, lighting: LightingAndBatterySystem, stove: GasStoveSystem, hazards: HouseHazardSystem) -> void`
  * `apply_instant_event(source_id: String, delta: float) -> void`
  * `start_reading_album() -> void`

### 4.3 `WaterSystem` (`scripts/systems/water_system.gd`)
* **Constantes:** `ROOF_TANK_CAPACITY_LITERS = 500.0`, `CLAY_FILTER_CAPACITY_LITERS = 8.0`, `CLAY_FILTER_SECONDS_PER_LITER = 15.0`.
* **Propriedades:** `roof_tank_liters: float`, `clay_filter_dirty_liters: float`, `clay_filter_clean_liters: float`.
* **Sinais:**
  * `roof_tank_changed(current_liters: float, max_liters: float)`
  * `clay_filter_changed(dirty_liters: float, clean_liters: float)`
  * `dirty_water_consumed_penalty()`
* **Métodos Públicos:**
  * `reset_water() -> void`
  * `draw_from_tap(target: ContainerData, liters: float) -> float`
  * `pour_into_clay_filter(source: ContainerData, liters: float) -> float`
  * `draw_from_clay_filter(target: ContainerData, liters: float) -> float`
  * `collect_rain_water(target: ContainerData, liters: float) -> float`
  * `purify_container_with_chlorine(target: ContainerData) -> bool`
  * `drink_from_container(source: ContainerData, vitals: SurvivalVitals, liters: float = 0.5) -> bool`

### 4.4 `FridgeSystem` (`scripts/systems/fridge_system.gd`)
* **Constantes:** `DOOR_OPEN_COLD_PENALTY = 8.0`, `HOURLY_DECAY_CLOSED = 1.0`, `SPOILAGE_THRESHOLD = 20.0`.
* **Propriedades:** `residual_cold: float` (100.0), `stored_items: Array[ItemData]`.
* **Sinais:**
  * `residual_cold_changed(cold_percent: float)`
  * `item_spoiled(item: ItemData)`
* **Métodos Públicos:**
  * `reset_fridge() -> void`
  * `open_door() -> void` *(aplica penalidade `-8%` de frio residual se sem energia)*
  * `add_item(item: ItemData) -> bool`
  * `remove_item(item: ItemData) -> bool`
  * `is_spoilage_risk() -> bool`

### 4.5 `GasStoveSystem` (`scripts/systems/gas_stove_system.gd`)
* **Propriedades:** `cylinder_gas_percent: float` (100.0), `has_regulator_leak: bool` (false).
* **Sinais:**
  * `gas_level_changed(gas_percent: float)`
  * `regulator_leak_changed(is_leaking: bool)`
  * `recipe_cooked(recipe_id: String)`
* **Métodos Públicos:**
  * `reset_stove() -> void`
  * `can_ignite(has_matches: bool) -> Dictionary` *(retorna `{"ok": bool, "reason_key": String}`)*
  * `replace_gas_cylinder() -> bool`
  * `repair_regulator() -> bool`
  * `boil_water(container: ContainerData, has_matches: bool) -> bool`
  * `brew_coffee(water_source: ContainerData, has_matches: bool) -> ItemData`
  * `cook_full_meal(water_source: ContainerData, has_matches: bool) -> Array[ItemData]` *(3 porções `+50%` fome)*

### 4.6 `CommsSystem` (`scripts/systems/comms_system.gd`)
* **Enum:** `enum RadioStation { OFF, CIVIL_DEFENSE, MUSIC }`
* **Propriedades:** `phone_battery_percent: float` (100.0), `phone_has_signal: bool` (true), `radio_battery_percent: float` (100.0), `current_station: RadioStation`.
* **Sinais:**
  * `phone_state_changed(battery_percent: float, has_signal: bool)`
  * `radio_state_changed(station: RadioStation, battery_percent: float)`
  * `radio_message_received(message_key: String, is_disturbing: bool)`
* **Métodos Públicos:**
  * `reset_comms() -> void`
  * `tune_radio(station: RadioStation) -> bool`
  * `recharge_radio_with_battery() -> bool`
  * `is_radio_truncated_phase() -> bool` *(true após H36 de confinamento)*

### 4.7 `HouseHazardSystem` (`scripts/systems/house_hazard_system.gd`)
* **Propriedades:** `locked_openings: Dictionary` *(chave: `opening_id: String`, valor: `bool`)*, `living_room_leak_active: bool`, `living_room_leak_sealed: bool`, `leak_bucket: ContainerData`.
* **Sinais:**
  * `opening_lock_changed(opening_id: String, room_id: String, is_locked: bool)`
  * `ceiling_leak_state_changed(is_active: bool, is_sealed: bool, has_bucket: bool)`
  * `hazard_injury_triggered(reason_key: String)`
* **Métodos Públicos:**
  * `reset_hazards() -> void`
  * `set_opening_locked(opening_id: String, room_id: String, locked: bool) -> void`
  * `has_unlocked_window_in_room(room_id: String) -> bool`
  * `place_bucket_under_leak(bucket: ContainerData) -> bool`
  * `remove_bucket_from_leak() -> ContainerData`
  * `seal_leak_with_tarp() -> bool`

### 4.8 `LightingAndBatterySystem` (`scripts/systems/lighting_battery_system.gd`)
* **Constantes:** `CANDLE_BURN_HOURS = 4.0`, `FLASHLIGHT_MAX_BATTERY = 100.0`.
* **Propriedades:** `flashlight_on: bool`, `flashlight_battery_percent: float`, `player_room_id: String`.
* **Sinais:**
  * `room_lighting_changed(room_id: String, is_lit: bool)`
  * `candle_extinguished(room_id: String, reason: String)` *(`"burned_out"` ou `"windstorm"`)*
  * `flashlight_battery_changed(battery_percent: float, is_on: bool)`
* **Métodos Públicos:**
  * `reset_lighting() -> void`
  * `set_player_room(room_id: String) -> void`
  * `light_candle_in_room(room_id: String, has_matches: bool) -> bool`
  * `extinguish_candles_in_room(room_id: String, reason: String = "windstorm") -> void`
  * `toggle_flashlight() -> bool`
  * `recharge_flashlight_with_battery() -> bool`
  * `is_room_lit(room_id: String) -> bool`

---

## 5. IDs Canônicos (Anti-Divergência entre Agentes)

### 5.1 Cômodos (`room_id`)
| `room_id` | Cômodo (PT-BR) |
| :--- | :--- |
| `kitchen` | Cozinha (pia, filtro de barro, geladeira, fogão P13, despensa) |
| `living_room` | Sala de Estar (sofá 4x, álbum de família, rádio, goteira D3 18:00) |
| `bedroom` | Quarto (cama 8x) |
| `bathroom` | Banheiro (torneira secundária) |
| `service_area` | Área de Serviço (baldes, galões, reserva de gás) |
| `garage` | Garagem (carro popular e porta-malas) |
| `veranda` | Varanda Frontal (vista para o lago, batidas D3 07:00) |
| `yard` | Quintal Externo (coleta de chuva, portão bloqueado D1 01:00, lago) |

### 5.2 Estabelecimentos do Dia 0 (`store_id`)
| `store_id` | Estabelecimento | Horário | Viagem | Chave de Nome (`store_name_key`) |
| :--- | :--- | :---: | :---: | :--- |
| `store_mercadinho` | Mercadinho do Bairro (Seu Geraldo) | `08:00–19:00` | `40 min` | `STORE_MERCADINHO_NAME` |
| `store_atacadao` | Atacadão Regional (Rodovia) | `07:00–21:00` | `120 min` | `STORE_ATACADAO_NAME` |
| `store_disk_gas` | Disk-Gás & Galões Valdomiro | `08:30–17:00` | `60 min` | `STORE_DISK_GAS_NAME` |
| `store_drogaria` | Drogaria São Pedro | `08:00–20:00` | `70 min` | `STORE_DROGARIA_NAME` |
| `store_casa_do_campo` | Casa do Campo (Ferragens) | `08:00–16:30` | `80 min` | `STORE_CASA_DO_CAMPO_NAME` |

### 5.3 Itens Canônicos (`item_id` & `res://resources/items/<item_id>.tres`)
| `item_id` | Item | `is_heavy` | `special_tag` / Notas |
| :--- | :--- | :---: | :--- |
| `item_water_pack` | Fardo Água Mineral 6x1.5L | `true` | `thirst_restore` |
| `item_water_gallon_20l` | Garrafão de Água 20L | `true` | `CONTAINER_GALLON_20L` (21 kg) |
| `item_rice_5kg` | Arroz 5kg | `false` | Ingrediente de refeição |
| `item_beans_5kg` | Feijão 5kg | `false` | Ingrediente de refeição |
| `item_crackers` | Bolachas | `false` | `is_dry_food = true` |
| `item_canned_food` | Enlatados | `false` | `hunger_restore` |
| `item_perishable_groceries` | Mantimentos Perecíveis (Frios/Carne) | `false` | `is_perishable = true` |
| `item_coffee_powder` | Café em Pó | `false` | Ingrediente para café quente |
| `item_hot_coffee` | Café Quente Passado *(craftado)* | `false` | `stress_relief = 25.0`, `temp_restore = 15.0` |
| `item_cooked_meal` | Porção de Refeição Completa *(craftado)* | `false` | `hunger_restore = 50.0` |
| `item_matches` | Caixa de Fósforos | `false` | `MATCHES` |
| `item_candles_pack` | Pacote de Velas (8 un) | `false` | `CANDLE` |
| `item_battery_aa` | Pilhas AA | `false` | `BATTERY_AA` |
| `item_gas_cylinder_p13` | Botijão de Gás P13 Reserva | `true` | `GAS_CYLINDER` (28 kg) |
| `item_gas_regulator` | Mangueira e Regulador de Gás Reserva | `false` | `REPAIRS_GAS_REGULATOR` |
| `item_chlorine_tablets` | Pastilhas de Cloro / Purificação | `false` | `PURIFIES_WATER` |
| `item_calming_meds` | Calmantes | `false` | `CALMING_MEDS` (`stress_relief = 40.0`) |
| `item_bandages` | Curativos | `false` | `CURES_INJURY` (`stress_relief = 5.0`) |
| `item_bucket_15l` | Balde Plástico 15L | `true` | `CONTAINER_BUCKET` |
| `item_black_tarp` | Lona Preta Reforçada | `true` | `SEALS_LEAK` |
| `item_insulating_tape` | Fita Isolante | `false` | `INSULATING_TAPE` |
| `item_tactical_flashlight` | Lanterna Tática | `false` | `FLASHLIGHT` |
| `item_smartphone` | Celular *(inicial)* | `false` | `PHONE` |
| `item_pocket_knife` | Canivete *(inicial)* | `false` | `POCKET_KNIFE` |

### 5.4 Contêineres Canônicos (`container_id`)
* `car_trunk` — Porta-malas do carro (garagem)
* `fridge` — Geladeira térmica (cozinha)
* `pantry` — Despensa (cozinha)
* `clay_filter` — Filtro de barro 8L (cozinha)
* `bucket_15l` — Balde plástico 15L
* `gallon_20l` — Garrafão de água 20L

---

## 6. Convenção de Prefixos `i18n` (`res://localization/translations.csv`)

Todas as chaves de tradução devem seguir estritamente estes prefixos:

| Prefixo | Uso | Exemplos Canônicos |
| :--- | :--- | :--- |
| `UI_` | HUD, botões, relógio, unidades, menus | `UI_CLOCK_D0`, `UI_CLOCK_ISOLATION`, `UI_CURRENCY_BRL`, `UI_UNIT_KG`, `UI_UNIT_LITERS`, `UI_DURATION_HM`, `UI_DURATION_M`, `UI_CAR_CONFIRM_TRIP`, `UI_PAUSE_TITLE` |
| `ITEM_` | Nomes (`*_NAME`) e descrições (`*_DESC`) de itens | `ITEM_BUCKET_NAME`, `ITEM_BUCKET_DESC`, `ITEM_GAS_P13_NAME`, `ITEM_BANDAGES_NAME` |
| `STORE_` | Nomes e status das 5 lojas | `STORE_MERCADINHO_NAME`, `STORE_ATACADAO_NAME`, `STORE_DISK_GAS_NAME`, `STORE_DROGARIA_NAME`, `STORE_CASA_DO_CAMPO_NAME`, `STORE_STATUS_OPEN`, `STORE_STATUS_CLOSED` |
| `DIALOG_` | Mensagens diegéticas, avisos de bloqueio, feedback de erro | `DIALOG_CAR_ROADS_BLOCKED`, `DIALOG_STORE_CLOSED`, `DIALOG_NOT_ENOUGH_MONEY`, `DIALOG_TRUNK_FULL`, `DIALOG_HANDS_OCCUPIED`, `DIALOG_NEED_MATCHES` |
| `RADIO_` | Transmissões da Defesa Civil, rádio truncado, estação musical | `RADIO_CIVIL_DEFENSE_D0`, `RADIO_LOCKDOWN_ALERT`, `RADIO_TRUNCATED_H36`, `RADIO_MUSIC_SOFT` |
| `EVENT_` | Notificações e SMS da linha do tempo (18 marcos) | `EVENT_SMS_WAKE_UP`, `EVENT_LOCKDOWN_SMS`, `EVENT_POWER_OUTAGE`, `EVENT_WATER_CUTOFF`, `EVENT_LAKE_OVERFLOW` |
| `GAMEOVER_` | Causas de Game Over e texto de Vitória da Demo | `GAMEOVER_THIRST`, `GAMEOVER_HUNGER`, `GAMEOVER_HYPOTHERMIA`, `GAMEOVER_PSYCHOSIS`, `GAMEOVER_VICTORY_DEMO_TITLE`, `GAMEOVER_VICTORY_DEMO_BODY` |
| `ACTION_` | Opções do `RadialMenu` contextual | `ACTION_OPEN`, `ACTION_DRINK`, `ACTION_FILL_BUCKET`, `ACTION_POUR_FILTER`, `ACTION_LIGHT_CANDLE`, `ACTION_SLEEP`, `ACTION_REST`, `ACTION_LOCK`, `ACTION_UNLOCK`, `ACTION_SEAL_LEAK`, `ACTION_REPAIR_REGULATOR`, `ACTION_READ_ALBUM` |
