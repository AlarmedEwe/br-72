# GAME DESIGN DOCUMENT (GDD) — 72 HORAS

* **Status:** Aprovado com Sistema de Logística D0 (Vertical Slice / Jam Scope)
* **Autor:** Lead Game Designer
* **Target Engine:** Godot 4 (GDScript, GL Compatibility / Jolt Physics)
* **Plataforma:** PC (Teclado + Mouse)
* **Idiomas (Vertical Slice):** Português (`pt_BR`), Inglês (`en`), Espanhol (`es`) — *Arquitetura pronta para versão final: CJK (`ja`, `zh_CN`), Cirílico (`ru`), Devanagari/Hindi (`hi`) e RTL (`ar`).*
* **Escopo:** Game Jam / Solo Dev (~30 a 32 minutos de partida por sessão)

---

## 1. Visão Geral & Preceito

### 1.1 Resumo Executivo
*72 Horas* é um jogo de gerenciamento de crise, logística doméstica e sobrevivência sob isolamento em perspectiva isométrica (3D low-poly com cel-shading simples renderizado em baixa resolução nativa `640x360`). 

O jogo divide-se em dois atos fundamentais:
1. **Dia 0 (D0 - A Corrida Pré-Crise / 07:00 às 01:00):** O jogador acorda às 07:00 com o alerta severo da Defesa Civil prevendo um evento crítico iminente. O jogador utiliza seu carro popular estacionado na garagem para realizar expedições diegéticas aos comércios da região (mercadinho, atacadista, farmácia, depósito de gás). Ele deve balancear **dinheiro (R$)**, **tempo de deslocamento**, **tempo de busca/fila por item** e os **horários de funcionamento comercial**, além da capacidade do porta-malas. Ao voltar, precisa descarregar e organizar os mantimentos antes das 01:00 da madrugada.
2. **Dias 1 a 3 (D1 a D3 - As 72 Horas de Confinamento Estrito):** À 01:00 do Dia 1, o evento climático/colapso atinge a região. As vias são bloqueadas pela Defesa Civil e o jogador **não pode mais sair da propriedade**. A sobrevivência depende estritamente do que foi estocado, da gestão das utilidades domésticas (água da caixa, filtro de barro, gás do botijão, frio residual da geladeira) e da estabilidade psicológica frente ao rádio truncado e à paranoia externa.

> **Nota Narrativa (Versão Jam vs. Final):** Na demo de Jam, o jogo encerra exatamente ao se completarem as 72 horas de confinamento (Dia 4, 01:00). A sirene ressoa e a transmissão de socorro cessa, mas o resgate jamais aparece — servindo de gancho temático para o colapso infinito da versão comercial.

### 1.2 Pilares de Design
1. **Logística Estratégica & FOMO (Dia 0):** O jogador é o único responsável pelo seu destino. Escolhas difíceis de tempo vs. dinheiro no D0 determinam a margem de erro durante a tempestade.
2. **Sobrevivência Tátil e Doméstica (Dias 1 a 3):** Tarefas domésticas verossímeis tornam-se vitais: carregar baldes, racionar o gás do botijão P13, filtrar água de chuva no filtro de barro e vedar janelas contra o vento.
3. **Controle Point & Click Diegético:** O carro, a despensa, a geladeira e o rádio são operados através de interfaces táteis e menus contextuais claros, sem necessidade de modelar cidades abertas em 3D.
4. **Paranoia & Degradação Psicológica:** A escuridão e as transmissões truncadas de rádio corroem a sanidade do protagonista, gerando distorções sensoriais e alucinações sonoras.

---

## 2. Parâmetros Temporais & Estrutura de Atos

### 2.1 Escala Temporal do Jogo
* **Proporção Base:** 1 hora in-game = **25 segundos reais**.
* **Duração Total da Sessão:** ~30 a 32 minutos de tempo real.
  * **Dia 0 (18h in-game / 07:00 às 01:00):** Consome de 5 a 7 minutos reais (avanço rápido ao viajar e fazer compras no menu do carro).
  * **Dias 1 a 3 (72h in-game / D1 01:00 a D4 01:00):** Consome ~25 minutos reais (tempo normal de exploração e sobrevivência na casa).
* **Modificadores de Aceleração Temporal:**
  * **Ação Ativa / Exploração na Casa:** 1.0x (25s por hora).
  * **Expedição de Carro (Viagem + Compras):** Tempo debitado instantaneamente no relógio com transição de tela.
  * **Aguardar / Descansar no Sofá:** 4.0x (~6.25s por hora).
  * **Dormir na Cama:** 8.0x (~3.1s por hora).

### 2.2 Diagrama do Core Loop Completo
```mermaid
flowchart TD
    subgraph ATO_1["ATO 1: DIA 0 — A CORRIDA (07:00 às 01:00)"]
        A0["07:00: Alerta no Rádio/Celular"] --> B0["Conferir Despensa & Orçamento Bancário"]
        B0 --> C0["Clicar no Carro na Garagem (Menu de Expedição)"]
        C0 --> D0{"Escolher Loja Aberta?"}
        D0 -- "Sim" --> E0["Selecionar Itens (Debita R$, Tempo de Fila e Carga)"]
        D0 -- "Não" --> F0["Aguardar Abertura Comercial ou Voltar"]
        E0 --> G0["Retorno do Carro: Tempo de Viagem Debitado"]
        G0 --> H0["Descarregar Porta-Malas para a Casa"]
        H0 --> I0{"Relógio >= 01:00 ou Dormir?"}
        I0 -- "Não" --> C0
    end

    subgraph ATO_2["ATO 2: DIAS 1 A 3 — AS 72 HORAS DE ISOLAMENTO"]
        I0 -- "Sim (01:00 AM)" --> J["Gatilho da Crise: Vias Bloqueadas / Carro Trancado"]
        J --> K["Monitorar Status Vitais & Utilidades"]
        K --> L{"Falha de Infraestrutura?"}
        L -- "Sim (Luz, Água, Goteiras)" --> M["Manejo Tátil (Velas, Filtro de Barro, Fogão P13)"]
        L -- "Não" --> N["Sintonizar Rádio / Descansar / Cuidar do Estresse"]
        M --> O["Avanço do Relógio 72h"]
        N --> O
        O --> P{"Completou 72h (D4 01:00)?"}
        P -- "Não" --> K
        P -- "Sim" --> Q["Fim da Demo: Sirene Distante & Resgate Fantasma"]
    end
```

---

## 3. Ato 1: Sistema de Expedições do Dia 0 (O Carro & As Compras)

O jogador **não dirige em um mapa 3D**. Ao clicar no carro estacionado na garagem da residência, abre-se uma interface diegética no estilo painel/prancheta automotiva com o mapa da região e lista de comércios.

```
+--------------------------------------------------------------------------+
|  PAINEL DO VEÍCULO — DIÁRIO DE BORDO & EXPEDIÇÃO        HORA: [ 08:30 ]  |
|  SALDO DISPONÍVEL: R$ 650,00       PORTA-MALAS: [ 35 / 100 kg ]          |
+--------------------------------------------------------------------------+
|  DESTINOS DISPONÍVEIS:                                                   |
|  [>] Mercadinho do Seu Geraldo   (Aberto: 08:00 - 19:00 | Viagem: 40 min) |
|  [ ] Atacadão Regional           (Aberto: 07:00 - 21:00 | Viagem: 120 min)|
|  [ ] Disk-Gás & Galões Valdomiro (Aberto: 08:30 - 17:00 | Viagem: 60 min) |
|  [ ] Drogaria São Pedro          (Aberto: 08:00 - 20:00 | Viagem: 70 min) |
|  [ ] Casa do Campo (Ferragens)   (Aberto: 08:00 - 16:30 | Viagem: 80 min) |
+--------------------------------------------------------------------------+
|  CARRINHO DE COMPRAS NA LOJA SELECIONADA:                                |
|  [+] Arroz 5kg               | R$ 28,00 | +5 kg | +10 min na fila        |
|  [+] Fardo Água Mineral 6x1.5L| R$ 18,00 | +9 kg | +15 min na fila        |
|  [+] Pacote Velas (8 un)     | R$ 14,00 | +1 kg | +5 min na fila         |
+--------------------------------------------------------------------------+
|  TEMPO ESTIMADO TOTAL DESTA VIAGEM: 1h 10min                             |
|  [ CONFIRMAR VIAGEM E COMPRAR ]              [ SAIR DO CARRO / VOLTAR ]  |
+--------------------------------------------------------------------------+
```

### 3.1 Mecânica do Triplo Gerenciamento no Dia 0
1. **Tempo Total da Expedição:**
   $$\text{Tempo Debitado} = \text{Tempo Viagem (Ida + Volta)} + \sum (\text{Tempo por Item})$$
   * Ir ao supermercado não custa só gasolina/distância: pegar 6 itens num atacadão lotado por causa do pânico da Defesa Civil adiciona 1h30 só de espera e fila de caixa!
2. **Orçamento Finito:**
   * O jogador começa com **R$ 650,00** de saldo disponível na conta. Cada compra subtrai o valor na hora.
3. **Capacidade do Porta-Malas:**
   * O carro comporta até **100 kg / 100 unidades de volume**.
   * Um botijão P13 pesa 28 kg; um garrafão de 20L pesa 21 kg. O jogador não consegue estocar tudo de uma vez.

### 3.2 Tabela de Estabelecimentos do Interior Paulista
| Estabelecimento | Horário Comercial | Tempo de Viagem (Total) | Perfil de Preço & Filas | Itens Chave Exclusivos |
| :--- | :---: | :---: | :--- | :--- |
| **Mercadinho do Bairro** *(Seu Geraldo)* | 08:00 - 19:00 | 40 min | Preços altos (+20%); filas rápidas (5-10 min/item). | Mantimentos avulsos, bolachas, café, fósforos, pilhas AA. |
| **Atacadão Regional** *(Rodovia)* | 07:00 - 21:00 | 120 min (2h) | Preços baixos (-30%); fardos grandes; filas caóticas (20-30 min/item). | Fardos de água 1.5L, sacos de arroz/feijão 5kg, fardos de velas, enlatados em atacado. |
| **Disk-Gás & Galões** *(Valdomiro)* | 08:30 - 17:00 | 60 min (1h) | Preço tabelado; filas médias (15-20 min/item). Fecha mais cedo! | **Botijão P13 reserva**, **Garrafão de Água 20L**, mangueira e regulador de gás reserva (repara/previne vazamento na troca do P13). |
| **Drogaria São Pedro** *(Farmácia)* | 08:00 - 20:00 | 70 min | Preço padrão; atendimento balcão (10-15 min/item). | Pastilhas de cloro/purificação, calmantes (reduzem estresse instantaneamente), curativos (tratam escoriações/cortes). |
| **Casa do Campo** *(Ferragens)* | 08:00 - 16:30 | 80 min | Loja técnica; fila curta (10 min/item). Fecha às 16:30! | **Baldes plásticos extras (15L)**, lona preta reforçada (veda goteira), fita isolante, lanterna tática. |

### 3.3 A Volta e a Logística de Descarregamento
* Ao confirmar a compra, a tela escurece e uma vinheta de áudio do carro rodando é tocada com o relógio avançando velozmente.
* O jogador reaparece na garagem da casa. O relógio foi atualizado.
* **O Porta-Malas Físico:** Os itens comprados são depositados no inventário do carro.
* O jogador deve interagir com o porta-malas aberto, pegar os recipientes/caixas e levá-los fisicamente até dentro de casa (um contêiner aberto por vez, respeitando o slot de mãos para cargas pesadas):
  * Alimentos perecíveis para a geladeira;
  * Não perecíveis para a despensa;
  * Galões de água e baldes para a cozinha/área de serviço.

### 3.4 O Gatilho da Crise (01:00 da Madrugada)
* Os fechamentos no D0 são escalonados: Casa do Campo (`16:30`), Disk-Gás (`17:00`), Mercadinho do Bairro (`19:00`), Drogaria (`20:00`) e Atacadão (`21:00`). Das **21:00 às 01:00**, todo o comércio está fechado — janela final para descarregar o carro, organizar os cômodos, abastecer o filtro de barro na pia da cozinha (enquanto ainda há rede) e dormir.
* Às **01:00 em ponto (D1)**:
  * Sirenes de alerta ecoam ao longe.
  * O smartphone recebe SMS de emergência com toque estridente: *"DEFESA CIVIL: ESTADO DE CALAMIDADE. ACESSOS RODOVIÁRIOS BLOQUEADOS. ISOLAMENTO OBRIGATÓRIO DE 72H"*.
  * O portão do quintal é bloqueado e o carro torna-se inoperante (mensagem: *"As estradas foram interditadas pela polícia. Sair agora seria fatal"*).
  * O relógio inicia a contagem oficial das **72 Horas de Crise**.

---

## 4. Ato 2: Sistemas de Sobrevivência & Status Vitais

Todos os atributos vitais variam de `0.0` a `100.0`.

| Atributo | Valor Inicial | Taxa de Variação Base | Fatores Agravantes | Efeitos no Limite Crítico |
| :--- | :---: | :--- | :--- | :--- |
| **Sede** | 100% | -10% por 6h in-game (~-1.7%/h) | Comer alimentos secos sem água. | `< 15%`: Visão borrada, -30% velocidade. `0% por 3h`: **Morte (Game Over)**. |
| **Fome** | 100% | -10% por 12h in-game (~-0.8%/h) | Esforço físico (carregar botijão/baldes). | `< 20%`: Estresse aumenta em dobro; sem sprint. `0%`: Dano vital. |
| **Temperatura** | 100% | Estável se abrigado e seco | Roupas molhadas da chuva (-5%/min); frio da madrugada. | `< 30%`: Tremores de tela. `< 10%`: **Hipotermia Fatal (Game Over)**. |
| **Fadiga** | 100% | -10% por 4h in-game (~-2.5%/h) | Não dormir por mais de 18h consecutivas. | `< 15%`: Protagonista sofre micro-apagões visuais (2s blackout). |
| **Estresse / Pânico**| 0% | +2% por hora na escuridão | Tempestade severa, barulhos externos, rádio macabro. | `> 80%`: Alucinações de batidas, aberração cromática. `100% por 1h`: **Surto Psicótico (Game Over)**. |

### 4.1 Mecânica Detalhada: Estresse & Pânico
* **Fontes de Pânico (+):**
  * Cômodo totalmente escuro (`+5%/hora`).
  * Relatórios do rádio com estática distorcida e avisos de óbitos (`+10%`).
  * Rajadas de vendaval sacudindo janelas sem tranca (`+8%`).
  * Vultos que passam pela varanda do lago (`+15%`).
* **Fontes de Alívio (-):**
  * Luz de vela acesa ou lamparina no cômodo (`-4%/hora`).
  * Café ou chá quente passado no fogão P13 (`-25%`).
  * Calmantes comprados na farmácia durante o D0 (`-40%`).
  * Sintonizar rádio em transmissão musical suave (`-5%/hora`).
  * Inspecionar Álbum de Família ou Livro na sala (`-15%`, requer 10s de leitura).
  * Aplicar **Curativos** quando ferido (remove estado `Ferimento Leve` e alivia `+5%` estresse).

### 4.2 Estado Condicional: Ferimento Leve (Escoriação / Corte)
* Realizar tarefas físicas no breu total, com `Fadiga < 20%`, ou manusear janelas durante rajadas de vendaval pode gerar um **Ferimento Leve** (`-15%` velocidade de caminhada e `+4%/h` de estresse contínuo por dor).
* Resolvido imediatamente com o uso de **Curativos** comprados na Drogaria São Pedro durante o D0.

---

## 5. Utilidades Domésticas & Simulação Tátil

```
       [Rede Pública de Água] (Corta D1 14:00)
                 |
                 v
         [Caixa d'Água 500L] (No forro da casa)
                 |
        +--------+--------+
        |                 |
        v                 v
 [Torneira Cozinha] [Torneira Banheiro]
        |
        v (Encher)
 [Balde / Garrafão 20L] <--- [Chuva Externa do Quintal] (Turva)
        |                               |
        +---------------+---------------+
                        |
                        v (Despejar)
            [Filtro de Barro Tradicional]
                        | (Vela cerâmica filtra 2L/h)
                        v
             [Água Potável 100% Segura]
```

### 5.1 Gestão de Água
* **Caixa d'Água (500L = 50 unidades):** Abastecida automaticamente até o corte da rede no Dia 1 às 14:00. Após o corte, cada acionamento de torneira consome a reserva.
* **Filtro de Barro:**
  * O clássico filtro paulista com vela cerâmica.
  * Recebe até 8L de água turva (coletada da chuva no quintal).
  * Filtra 1L a cada 15 segundos reais, convertendo em `Água Potável`.
  * Água de chuva consumida crua causa náusea, vômito e perda severa de hidratação.
* **Garrafões de 20L:** Se comprados no Dia 0 no Disk-Gás, garantem a sobrevivência hídrica sem depender do quintal.

### 5.2 Eletricidade & Frio Residual da Geladeira
* **Queda da Rede (Dia 1 às 10:00):** Iluminação geral apaga em definitivo.
* **Geladeira Térmica:**
  * Mantém medidor de `Frio Residual (100% a 0%)`.
  * Sem eletricidade, degrada `1% por hora fechada`.
  * **Penalidade de Abertura:** Cada abertura da porta consome `8% de frio residual` instantaneamente.
  * Alimentos perecíveis estragam rapidamente quando o frio fica abaixo de 20%.

### 5.3 Gás de Cozinha (Botijão P13) & Cocção
* O fogão precisa de fósforo ativo no bolso para ignição.
* Se o jogador comprou um **Botijão P13 reserva** no Dia 0, ele pode substituir o botijão quando o primário secar.
* **Vazamento no Regulador:** A troca do botijão (ou desgaste acumulado) pode apresentar falha de vedação no regulador, bloqueando o acendimento seguro e elevando o estresse (`+3%/h` pelo cheiro de gás) até ser substituído pela **Mangueira e Regulador Reserva** comprados no Disk-Gás.
* **Receitas:**
  * *Ferver Água da Chuva:* Água Turva + Fogo = Água Potável Fervida.
  * *Café Quente Passado:* Água + Café = Café Quente (-25% Estresse, +15% Temperatura).
  * *Refeição Completa:* Pacote de Arroz/Feijão + Água = 3 Porções Nutritivas (+50% Fome cada).

### 5.4 Rádio & Celular
* **Rádio a Pilha:** Canal primordial de informação (consome pilhas AA). Transmissões agendadas relatam o avanço da catástrofe. A partir da H36 do confinamento, as transmissões tornam-se inconsistentes, revelando o colapso dos próprios órgãos públicos.
* **Celular:** Sinal zera no Dia 1; bateria encerra na H18 do confinamento.

### 5.5 Iluminação Doméstica (Velas & Lanterna Tática)
* **Velas:** Requerem fósforos para acender, queimam por **4 horas in-game** por unidade e mantêm o cômodo iluminado (`-4%/h` estresse). Velas próximas a janelas destrancadas apagam durante o vendaval (D1 22:00).
* **Lanterna Tática:** Ilumina o cômodo onde o jogador está sem depender da rede elétrica, consumindo bateria recarregável com **Pilhas AA** avulsas.

---

## 6. Sistema de Controle, Inventário & Interação

### 6.1 Controles Point & Click
* **LMB (Botão Esquerdo):**
  * Clique no piso: Move o personagem via `NavigationAgent3D`.
  * Clique em Objeto: O personagem navega até a proximidade e abre o **Menu Contextual Radial**.
* **RMB (Botão Direito):** Cancela movimentação ou fecha interfaces abertas.
* **Barra de Espaço:** Pausa / Janela de Status.

### 6.2 Inventário Híbrido (Bolsos + Mãos)
1. **4 Slots de Bolso (Itens Rápidos):**
   * Fósforos, Canivete, Pilhas AA, Remédios/Calmantes, Celular.
2. **1 Slot Ativo de Mãos (Item Volumoso / Duas Mãos):**
   * O personagem transporta **apenas um item volumoso por vez**:
     * Balde de Água (cheio ou vazio);
     * Garrafão de 20 Litros;
     * Botijão de Gás P13;
     * Caixa de Mantimentos do Porta-Malas.
   * *Penalidade:* -25% de velocidade ao caminhar segurando objeto de duas mãos.

---

## 7. Cronograma Completo dos Eventos (Linha do Tempo D0 a D3)

> **Nota de Tempo Real:** A coluna *Minuto Real (1.0x)* reflete a escala base contínua de **25s por hora in-game** a partir de D0 07:00 (`0:00`). Em uma sessão real, os saltos de viagem de carro no D0 e a aceleração de descanso/sono (`4.0x`/`8.0x`) nos D1–D3 comprimem a duração total para ~30–32 minutos.

| Momento In-Game | Minuto Real (1.0x) | Fase | Evento & Descrição | Consequência & Ação do Jogador |
| :---: | :---: | :---: | :--- | :--- |
| **D0 - 07:00** | 0:00 | **Dia 0** | **Despertar & Alerta Inicial** | Celular toca com alarme da Defesa Civil. Atacadão já aberto (07:00). |
| **D0 - 08:00** | 0:25 | Dia 0 | Abertura do Comércio Local | Mercadinho, Farmácia e Ferragens abrem as portas. |
| **D0 - 08:30** | 0:38 | Dia 0 | Abertura do Disk-Gás Valdomiro | Chance de garantir botijão P13, regulador e galões 20L. |
| **D0 - 16:30** | 3:58 | Dia 0 | Fechamento da Casa do Campo | Ferragens encerra expediente. Não é mais possível comprar baldes/lonas/lanterna. |
| **D0 - 17:00** | 4:10 | Dia 0 | Fechamento do Disk-Gás Valdomiro | Depósito de gás encerra expediente. Última chamada antes das 17h. |
| **D0 - 19:00** | 5:00 | Dia 0 | Fechamento do Mercadinho do Bairro | Mercadinho encerra; restam Drogaria (20h) e Atacadão (21h). |
| **D0 - 20:00** | 5:25 | Dia 0 | Fechamento da Drogaria São Pedro | Farmácia fecha; não é mais possível comprar calmantes, cloro ou curativos. |
| **D0 - 21:00** | 5:50 | Dia 0 | **Encerramento Geral do Comércio** | Atacadão fecha. Janela final (21h–01h) para descarregar o carro e organizar a casa. |
| **D1 - 01:00** | 7:30 | **72h (H00)** | **O APOCALIPSE: Bloqueio Total** | Sirenes na rodovia. Vias interditadas. Início oficial das 72h de confinamento. |
| **D1 - 10:00** | 11:15 | 72h (H09) | **Queda da Rede Elétrica** | Luzes da casa apagam. Geladeira entra em declínio térmico. |
| **D1 - 14:00** | 12:55 | 72h (H13) | **Corte do Fornecimento de Água** | Torneiras secam; apenas a caixa d'água restante funciona. |
| **D1 - 22:00** | 16:15 | 72h (H21) | Início do Vendaval Severo | Rajadas sacudem a casa. Velas perto de janelas destrancadas apagam. |
| **D2 - 08:00** | 20:25 | 72h (H31) | Chuva Ácida / Torrencial | Oportunidade para posicionar baldes no quintal. |
| **D2 - 16:00** | 23:45 | 72h (H39) | **Rádio com Informações Truncadas** | Mensagem contraditória da Defesa Civil sobre contaminação e abrigos invadidos. |
| **D2 - 23:00** | 26:40 | 72h (H46) | **Transbordamento do Lago** | Águas invadem o quintal frontal até a beira da varanda. |
| **D3 - 07:00** | 30:00 | 72h (H54) | Vultos e Batidas na Varanda | Ruídos na porta. Causa pico de estresse (+20%). Trancar portas alivia o medo. |
| **D3 - 18:00** | 34:35 | 72h (H65) | Goteira Severa na Sala | Telha racha com vento. Exige colocar balde embaixo ou vedar com lona. |
| **D4 - 01:00** | 37:30 | **Fim (H72)**| **Término das 72 Horas** | Alarme do rádio toca. Sirene final ressoa ao longe. Resgate não aparece (Vitória na Demo). |

---

## 8. Arquitetura Técnica Godot 4

### 8.1 Singletons (Autoloads)
1. **`GameManager` (`res://scripts/autoloads/game_manager.gd`):** Estado global da partida (`PHASE_D0_SHOPPING`, `PHASE_72H_SURVIVAL`, `GAME_OVER`, `VICTORY_DEMO`).
2. **`TimeManager` (`res://scripts/autoloads/time_manager.gd`):** Controla o tempo contínuo desde D0 07:00 até D4 01:00 (90 horas totais de simulação).
3. **`ShoppingManager` (`res://scripts/autoloads/shopping_manager.gd`):** Gerencia o saldo bancário, o estado do porta-malas do carro e a transição das expedições.
4. **`EventManager` (`res://scripts/autoloads/event_manager.gd`):** Dispara os eventos da tabela horária programada.
5. **`LocalizationManager` (`res://scripts/autoloads/localization_manager.gd`):** Controla troca dinâmica de idioma via `TranslationServer`, seleção de fonte fallback e formatação cultural (moeda, unidades e datas).

### 8.2 Recursos Customizados (`Resource` - `.tres`)
> **Regra de i18n:** Nenhum `Resource` armazena texto literal exibível. Todos os campos textuais guardam **Chaves de Tradução** resolvidas via `tr()`.

#### `ItemData.gd` (`res://scripts/resources/item_data.gd`)
```gdscript
class_name ItemData
extends Resource

@export var id: String = ""
@export var name_key: String = "" # Ex: "ITEM_BUCKET_NAME"
@export var desc_key: String = "" # Ex: "ITEM_BUCKET_DESC"
@export var icon: Texture2D
@export var is_heavy: bool = false
@export var is_perishable: bool = false
@export var is_dry_food: bool = false
@export var hunger_restore: float = 0.0
@export var thirst_restore: float = 0.0
@export var temp_restore: float = 0.0
@export var fatigue_restore: float = 0.0
@export var stress_relief: float = 0.0
@export var max_durability: float = 100.0
@export var special_tag: String = "" # Ex: "CURES_INJURY", "REPAIRS_GAS_REGULATOR", "PURIFIES_WATER", "SEALS_LEAK"

func get_localized_name() -> String:
	return tr(name_key)

func get_localized_desc() -> String:
	return tr(desc_key)
```

#### `StoreData.gd` (`res://scripts/resources/store_data.gd`)
```gdscript
class_name StoreData
extends Resource

@export var store_id: String = ""
@export var store_name_key: String = "" # Ex: "STORE_MERCADINHO_NAME"
@export var open_hour: int = 8
@export var open_minute: int = 0
@export var close_hour: int = 19
@export var close_minute: int = 0
@export var travel_time_minutes: int = 40
@export var catalog: Array[StoreItem] = []

func is_open_at(hour: int, minute: int) -> bool:
	var current_min := hour * 60 + minute
	var open_min := open_hour * 60 + open_minute
	var close_min := close_hour * 60 + close_minute
	return current_min >= open_min and current_min < close_min
```

#### `StoreItem.gd` (`res://scripts/resources/store_item.gd`)
```gdscript
class_name StoreItem
extends Resource

@export var item_data: ItemData
@export var price_brl: float = 20.0
@export var search_and_queue_time_minutes: int = 10
@export var weight_kg: float = 2.0
```

#### `CarCargo.gd` (`res://scripts/resources/car_cargo.gd`)
```gdscript
class_name CarCargo
extends Resource

const MAX_WEIGHT_KG: float = 100.0
var current_weight_kg: float = 0.0
var stored_items: Array[ItemData] = []

func can_add(weight: float) -> bool:
	return current_weight_kg + weight <= MAX_WEIGHT_KG

func add_item(item: ItemData, weight: float) -> bool:
	if can_add(weight):
		stored_items.append(item)
		current_weight_kg += weight
		return true
	return false
```

#### `ContainerData.gd` (`res://scripts/resources/container_data.gd`)
```gdscript
class_name ContainerData
extends Resource

enum LiquidType { EMPTY, CLEAN_WATER, DIRTY_WATER, BOILED_WATER }

@export var container_id: String = ""
@export var name_key: String = "" # Ex: "ITEM_BUCKET_NAME"
@export var capacity_liters: float = 15.0 # Balde 15L, Garrafão 20L, Filtro 8L
@export var current_liters: float = 0.0
@export var liquid_type: LiquidType = LiquidType.EMPTY
@export var is_heavy: bool = true

func is_full() -> bool:
	return current_liters >= capacity_liters

func is_potable() -> bool:
	return liquid_type == LiquidType.CLEAN_WATER or liquid_type == LiquidType.BOILED_WATER
```

---

## 9. Arquitetura de Localização (i18n), CJK, Cirílico, Índico & RTL

Embora o Vertical Slice estreie com **Português (`pt_BR`)**, **Inglês (`en`)** e **Espanhol (`es`)**, toda a camada de UI e texto do projeto nasce preparada para suportar a grade completa da versão final:
* **CJK:** Japonês (`ja`), Chinês Simplificado/Tradicional (`zh_CN`/`zh_TW`).
* **Cirílico:** Russo (`ru`).
* **Índico (Abugida / Devanagari):** Hindi (`hi`, padrão comercial indiano; extensível para Tamil/Bengali).
* **RTL (*Right-to-Left*) / Verticais:** Árabe (`ar`) e leitura tradicional vertical (*Tategaki*).

### 9.1 Desacoplamento Crítico: Mundo 3D Lo-Fi vs. UI Nítida
* **O Problema:** O mundo 3D usa resolução nativa baixa (`640x360` com *Nearest Neighbor*). Ideogramas complexos (Kanji/Hanzi) e ligaduras finas (Devanagari/Árabe) renderizados dentro de um viewport `640x360` se tornam manchas ilegíveis.
* **A Arquitetura Obrigatória:**
```
Main (Node)
├── SubViewportContainer (Stretch = true, Texture Filter = Nearest)
│   └── SubViewport (640x360)
│       └── World3D (Casa, Quintal, Câmera Isométrica, Player)
└── UILayer (CanvasLayer — Renderiza na resolução nativa da janela, ex: 1920x1080)
    ├── HUD (Relógio, Status, Inventário)
    ├── CarExpeditionMenu
    └── DialogBox
```
* **Resultado:** O cenário 3D com cel-shading simples mantém o pixel-art/low-poly retrô intacto em `640x360`, enquanto todos os textos da UI são renderizados em alta definição e perfeitamente legíveis em qualquer sistema de escrita.

### 9.2 Pipeline de Arquivos, Plurais Eslavos & Regra de Ouro das Strings
* **Formato dos Arquivos:**
  * **Vertical Slice:** Tabela mestra `res://localization/translations.csv` (colunas: `keys`, `pt_BR`, `en`, `es`, reservando colunas para expansão).
  * **Versão Final (Migração Obrigatória para `.po` / Gettext):** Para o **Russo (`ru`)**, o sistema de plurais possui **3 formas gramaticais distintas** dependendo da terminação numérica (ex: `1 бутылка`, `2-4 бутылки`, `5-20 бутылок`). Um `.csv` simples não trata plurais dinâmicos; portanto, contagens de itens/horas na versão final devem usar arquivos `.po` nativos e chamadas `tr_n(singular_key, plural_key, count)`.
* **Proibição de Concatenação & Strings Hardcoded:**
  * Nunca concatenar partes de frases (ex: `"Dia " + str(d)` quebra a ordem gramatical de japonês/chinês/hindi).
  * Usar sempre **placeholders nomeados** com `.format()`:
    * `pt_BR`: `"DIA {day} — {hour}:{min}"` -> `DIA 0 — 07:30`
    * `ja`: `"{day}日目 — {hour}:{min}"` -> `0日目 — 07:30`
    * `ru`: `"ДЕНЬ {day} — {hour}:{min}"` -> `ДЕНЬ 0 — 07:30`
    * `hi`: `"दिन {day} — {hour}:{min}"` -> `दिन 0 — 07:30`
* **Numerais em Hindi (`hi`):** Recomenda-se manter numerais arábicos ocidentais (`0-9`) para relógio, preços e porcentagens (padrão em jogos e UIs digitais na Índia para leitura instantânea).

### 9.3 Tipografia, Font Fallbacks, Text Shaping & Quebra de Linha
1. **Cadeia de Fontes Fallback (`Theme` Global):**
   * Configurar uma fonte estilizada primária para caracteres latinos (`pt_BR`, `en`, `es`).
   * Atribuir na propriedade `Font.fallbacks` os conjuntos específicos para cada família de escrita:
     * **Cirílico (`ru`):** *Noto Sans* / *PT Sans* (ou pixel font com bloco `Cyrillic` completo).
     * **Devanagari (`hi`):** *Noto Sans Devanagari* (com tabelas OpenType `GSUB`/`GPOS` completas).
     * **CJK (`ja`, `zh_CN`):** *Noto Sans CJK JP/SC* ou *DotGothic16*.
     * **RTL (`ar`):** *Noto Sans Arabic*.
2. **Text Shaping Complexo Obrigatório (Regra para Hindi/Devanagari):**
   * A escrita **Devanagari (`hi`)** é um *abugida* complexo com fusão de consoantes (ligaduras), linha superior contínua (*shirorekha*) e vogais posicionadas acima/abaixo da linha base (*matras*).
   * **Regra de Build:** Jamais desativar o módulo **`TextServerAdvanced` (ICU + HarfBuzz)** nas configurações do projeto ou Export Templates (usar `TextServerFallback` quebra completamente textos em Hindi e Árabe).
3. **Quebra de Linha Sem Espaços (Regra Obrigatória CJK):**
   * Idiomas como japonês e chinês **não utilizam espaços entre palavras**.
   * Todo `Label` e `RichTextLabel` deve obrigatoriamente usar **`autowrap_mode = TextServer.AUTOWRAP_WORD_SMART`** (jamais usar `AUTOWRAP_WORD`, que causa vazamento de texto fora da caixa em textos CJK).

### 9.4 Direção de Leitura & Layout Adaptativo (RTL, Expansão & Tategaki)
* **Espelhamento Automático RTL (`LAYOUT_DIRECTION_LOCALE`):**
  * O nó raiz da UI (`Control`) e os containers de lista/barras devem usar `layout_direction = Control.LAYOUT_DIRECTION_LOCALE`.
  * Evitar `horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT` em rótulos de UI; deixar o alinhamento seguir a direção do locale.
* **Containers Elásticos & Margens de Segurança (Sem Tamanhos Fixos):**
  * Todos os botões e painéis usam `MarginContainer`, `VBoxContainer` e `HBoxContainer` adaptativos.
  * **Expansão Horizontal:** Prever **+35% de largura** (Espanhol e especialmente **Russo** produzem palavras muito mais longas em botões e menus curtos).
  * **Expansão Vertical (Line Height & Padding):** Prever **+35% a +40% de altura/padding vertical** para evitar cortes (*clipping*) nos diacríticos empilhados acima e abaixo da linha no **Devanagari (`hi`)** e nos ideogramas CJK.
* **Leitura Vertical (*Tategaki* para Documentos Futuros):**
  * Interfaces sistêmicas (HUD, Painel do Carro, Menu) mantêm layout horizontal padrão da indústria mesmo em `ja`/`zh`.
  * Para notas diegéticas (cartas, recortes de jornal, avisos da Defesa Civil na porta), cria-se um componente isolado `DiegeticDocumentViewer` que alterna o texto para orientação vertical (`TextServer.DIRECTION_TTB`) apenas quando o locale exigir leitura tradicional vertical.

---

## 10. Scripts de Implementação Essenciais (i18n-Ready)

### 10.1 `TimeManager.gd` Atualizado (D0 + 72H + Localização)
```gdscript
extends Node

signal hour_passed(total_hours: int, display_time: String)
signal day_phase_changed(is_d0: bool)
signal crisis_started()

const REAL_SECONDS_PER_GAME_HOUR: float = 25.0
const D0_START_HOUR: int = 7 # Inicia às 07:00 do Dia 0
const CRISIS_TRIGGER_HOUR: int = 25 # D1 01:00 (18 horas após início)
const TOTAL_GAME_HOURS: int = 97 # D4 01:00 (18h D0 + 72h Isolamento)

var elapsed_virtual_minutes: float = D0_START_HOUR * 60.0
var time_scale: float = 1.0
var is_d0: bool = true
var last_emitted_hour: int = D0_START_HOUR

func _process(delta: float) -> void:
	if GameManager.is_game_over:
		return
		
	var minutes_per_second: float = 60.0 / REAL_SECONDS_PER_GAME_HOUR
	elapsed_virtual_minutes += delta * minutes_per_second * time_scale
	
	_check_timeline_events()

func advance_minutes_instant(minutes: int) -> void:
	elapsed_virtual_minutes += float(minutes)
	_check_timeline_events()

func _check_timeline_events() -> void:
	var total_hours: int = int(elapsed_virtual_minutes / 60.0)
	
	while last_emitted_hour < total_hours:
		last_emitted_hour += 1
		hour_passed.emit(last_emitted_hour, get_formatted_clock())
	
	if is_d0 and total_hours >= CRISIS_TRIGGER_HOUR:
		is_d0 = false
		day_phase_changed.emit(false)
		crisis_started.emit()
		
	if total_hours >= TOTAL_GAME_HOURS:
		GameManager.trigger_victory()

func get_formatted_clock() -> String:
	var total_hours: int = int(elapsed_virtual_minutes / 60.0)
	var hour_of_day: int = total_hours % 24
	var minute_of_hour: int = int(elapsed_virtual_minutes) % 60
	var h_str := "%02d" % hour_of_day
	var m_str := "%02d" % minute_of_hour
	
	if total_hours < CRISIS_TRIGGER_HOUR:
		return tr("UI_CLOCK_D0").format({"hour": h_str, "min": m_str})
	else:
		var isolation_hour: int = total_hours - CRISIS_TRIGGER_HOUR
		var isolation_day: int = (isolation_hour / 24) + 1
		return tr("UI_CLOCK_ISOLATION").format({"day": isolation_day, "hour": h_str, "min": m_str})
```

### 10.2 `CarInteractable.gd` (Menu do Carro com Chaves de Tradução)
```gdscript
extends Interactable3D

@export var car_screen_scene: PackedScene

func interact(_player: Node3D) -> void:
	if not TimeManager.is_d0:
		UIManager.show_dialog(tr("DIALOG_CAR_ROADS_BLOCKED"))
		return
		
	UIManager.open_car_expedition_menu()
```

### 10.3 `LocalizationManager.gd` (Troca de Idioma e Formatação)
```gdscript
extends Node

signal locale_changed(new_locale: String)

const SUPPORTED_LOCALES := ["pt_BR", "en", "es"]

func set_locale(locale_code: String) -> void:
	TranslationServer.set_locale(locale_code)
	locale_changed.emit(locale_code)

func format_currency(amount_brl: float) -> String:
	# Mantém R$ diegético (interior de SP), mas respeita separador decimal do locale
	var formatted_num := "%.2f" % amount_brl
	if TranslationServer.get_locale() in ["pt_BR", "es"]:
		formatted_num = formatted_num.replace(".", ",")
	return tr("UI_CURRENCY_BRL").format({"value": formatted_num})
```

---

## 11. Matriz MoSCoW Atualizada para Produção Solo (7 a 10 Dias)

* **Must Have:**
  * Movimentação Point & Click e malha de navegação na casa e quintal.
  * Arquitetura de UI desacoplada do SubViewport 640x360 (UI nítida para múltiplos alfabetos).
  * Pipeline de localização CSV (`pt_BR`, `en`, `es`) sem strings hardcoded + `AUTOWRAP_WORD_SMART` e `LAYOUT_DIRECTION_LOCALE`.
  * Relógio unificado (D0 das 07:00 às 01:00 + 72h das 01:00 às 01:00 do D4).
  * Menu diegético do Carro com cálculo de tempo de viagem + tempo de fila por item + débito em R$.
  * Porta-malas onde os itens comprados surgem para transporte físico.
  * Fome, Sede, Temperatura e Estresse com decaimento.
  * Filtro de barro funcional e corte de água/luz.
* **Should Have:**
  * Seletor de idioma no Menu Principal e Pausa com atualização em tempo real (`NOTIFICATION_TRANSLATION_CHANGED`).
  * Fontes Fallback (CJK, Cirílico e Devanagari) já vinculadas no `Theme` global e `TextServerAdvanced` validado.
  * Alertas sonoros no rádio com vinhetas da Defesa Civil (legendas traduzidas).
  * Degradação do frio da geladeira com penalidade de abertura de porta.
  * Horários comerciais bloqueando compras fora da janela das lojas.
* **Could Have:**
  * Animação do lago subindo visualmente até a varanda no Dia 2.
  * Efeito de chuva no parabrisa ao navegar no menu do carro no fim da tarde.
* **Won't Have:**
  * Dublagem completa em múltiplos idiomas no Vertical Slice (manter áudio em português brasileiro atmosférico / estática de rádio + legendas localizadas).
  * Mapa de direção de carro 3D ou minigame de direção.
  * NPCs atendentes modelados em 3D.
  * Exploração a pé além dos limites do portão.
