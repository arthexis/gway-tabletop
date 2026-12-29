# Capability matrix v1 / 72

Frozen baseline 56e81b1. Each row weighs one. A = extension, I = implemented, S = implemented plus a positive simulated provider assertion. Branch S marks require green CI before acceptance. Physical acceptance requires an authorized TTS session and actor, effect and audience evidence. No such credit in this change.

Baseline 33/72 implemented (46%), 21/72 simulated (29%), 0/72 physical. P0 candidate 40/72 implemented (56%), 30/72 simulated (42%), 0/72 physical. B3 and E1 now have explicit provider evidence. S measures the provider contract only. Lua doubles independently exercise behavior. E2 is a local host binding for a trusted single operator, never an assertion about the Remote caller’s Steam identity.

P1 candidate 53/72 implemented (74%), 53/72 with simulated provider assertions (74%), 0/72 physical. These are narrowly scoped examples. S for F4 is a fixed notification to the consenting host. E4 is a single marked test card revealed locally, without a general hand reader. G6–G8 cover only the locally granted action, including one optional Tomo Pase. A9 covers the lab counter and interruption flag. No general engine restore, authenticated remote-player binding or multi-user privacy claim. See the separate physical gates below.

After #37 and #38 on main 508c6f4, the [offline copy updater](SAVE_UPGRADE.md) adds migration and rollback checks to the A4–A7 recovery workflow. This is a local file operation outside MCP. Keep 53/72 implemented and simulated, 0/72 physically credited. The [saved-table fixture](tests/saved_table.json) and [migration tests](tests/test_save_upgrade.py) exercise persistence independently of editor replies.

P2 local checkpoints, art-only revisions and redacted save comparisons strengthen recovery without adding a new MCP operation. See [active-state updates](SAVE_UPGRADE.md#existing-games-with-active-state-or-custom-scripts). No additional physical acceptance is claimed.

The [single-view physical update and rollback](SAVE_UPGRADE.md#physical-round-trip-and-hand-position-drift) is partial evidence outside MCP. Hand coordinates drifted after loading and saving. The ledger remains **67/72 simulated, 0/72 end-to-end MCP**. Neither two-seat gate was exercised.

Physical gate | Status | Evidence required
---|---|---
Public Lab | Pending | Two ordinary seats, no hand use, observed action and rejection, independently recorded effect and receipt
Native hand privacy | Pending | Hands enabled, normal hiding, two ordinary non-teammate views, private synthetic marker visible to owner only, absent from public replies and events

P2 adds 14 scoped examples, bringing the candidate to **67/72 (93%) implemented and simulated**, with **0/72 physical**. Consult the [P2 operation limits](LAB.md#generic-lab-tools) before using a row. The native guard covers only Delete and Cut, the color tab contains only a public count, and hand geometry is limited to a single empty hand in an empty lab. The five remaining rows are P3. A local save migration adds no extra row.

See [protocol and acceptance](LAB.md), [provider tests](tests/test_lab.py), [Lua doubles](tests/lab.lua), [legacy suite](tests/test_mcp.py) and [copy lifecycle](tests/test_lifecycle.py). P0/P1 on an existing feature is a verification priority.

ID | Intent | Priority | Baseline | P0 | P1 | P2
---|---|---|---|---|---|---
A1 | Sondear el editor | P0 | S | S | S | S
A2 | Comprobar el puente Lua | P0 | S | S | S | S
A3 | Consultar permiso Utility | P0 | S | S | S | S
A4 | Observar un guardado | P0 | S | S | S | S
A5 | Verificar copia nueva | P0 | S | S | S | S
A6 | Evaluar recarga | P0 | S | S | S | S
A7 | Solicitar recarga única | P0 | S | S | S | S
A8 | Negociar capacidades | P0 | A | S | S | S
A9 | Restaurar estado lógico | P1 | A | A | S | S
B1 | Contar objetos públicos | P1 | S | S | S | S
B2 | Leer turno nativo | P1 | S | S | S | S
B3 | Consultar mesa de póker | P0 | I | S | S | S
B4 | Listar mazos activos | P1 | I | I | S | S
B5 | Inspeccionar un mazo | P1 | S | S | S | S
B6 | Consultar orden secreto | P2 | S | S | S | S
B7 | Leer cambios recientes | P0 | S | S | S | S
B8 | Diagnosticar sincronía | P1 | S | S | S | S
B9 | Reanudar con cursor | P0 | A | S | S | S
C1 | Barajar | P1 | I | I | S | S
C2 | Cortar el mazo | P1 | I | I | S | S
C3 | Robar a la mesa | P1 | I | I | S | S
C4 | Repartir a un asiento | P0 | S | S | S | S
C5 | Mover carta suelta | P1 | I | I | S | S
C6 | Voltear carta | P1 | I | I | S | S
C7 | Recoger cartas activas | P1 | I | I | S | S
C8 | Unir una pila elegida | P0 | A | S | S | S
C9 | Extraer de contenedor | P1 | A | A | S | S
D1 | Inspeccionar figura | P1 | S | S | S | S
D2 | Resaltar figura | P1 | S | S | S | S
D3 | Resolver selección pública | P0 | A | S | S | S
D4 | Inspeccionar zona | P0 | A | S | S | S
D5 | Trasladar pieza | P1 | A | A | S | S
D6 | Rotar pieza | P1 | A | A | S | S
D7 | Depositar en zona | P1 | A | A | S | S
D8 | Bloquear una pieza | P2 | A | A | A | S
D9 | Lanzar dado | P2 | A | A | A | S
E1 | Consultar mano permitida | P0 | I | S | S | S
E2 | Vincular actor y asiento | P0 | A | S | S | S
E3 | Comprobar audiencia | P0 | A | S | S | S
E4 | Jugar desde una mano | P1 | A | A | S | S
E5 | Recibir elección local | P1 | A | A | S | S
E6 | Gestionar zonas de mano | P2 | A | A | A | S
E7 | Señalar punto | P2 | A | A | A | S
E8 | Orientar cámara | P2 | A | A | A | S
E9 | Cambiar turno nativo | P2 | A | A | A | S
F1 | Leer reglas públicas | P1 | S | S | S | S
F2 | Actualizar reglas públicas | P1 | S | S | S | S
F3 | Anunciar a la mesa | P1 | S | S | S | S
F4 | Notificar en privado | P1 | A | A | S | S
F5 | Gestionar nota restringida | P2 | A | A | A | S
F6 | Abrir o cerrar inspector | P1 | A | A | S | S
F7 | Pedir confirmación | P1 | A | A | S | S
F8 | Mostrar marcador | P2 | A | A | A | S
F9 | Anotar el tablero | P2 | A | A | A | S
G1 | Consultar duelo de póker | P1 | S | S | S | S
G2 | Cambiar o conservar | P1 | S | S | S | S
G3 | Consultar partida Masters | P1 | I | I | S | S
G4 | Leer mano de Masters | P1 | I | I | S | S
G5 | Ejecutar jugada Masters | P1 | I | I | S | S
G6 | Listar acciones legales | P1 | A | A | S | S
G7 | Previsualizar una acción | P1 | A | A | S | S
G8 | Ejecutar Pase o Suerte | P1 | A | A | S | S
G9 | Arbitrar acción nativa | P2 | A | A | A | S
H1 | Crear pieza de plantilla | P2 | A | A | A | S
H2 | Retirar pieza creada | P2 | A | A | A | S
H3 | Actualizar contador | P2 | A | A | A | S
H4 | Gestionar reloj | P2 | A | A | A | S
H5 | Ajustar cuadrícula | P3 | A | A | A | A
H6 | Cambiar ambiente visual | P3 | A | A | A | A
H7 | Configurar física | P3 | A | A | A | A
H8 | Consultar servicio externo | P3 | A | A | A | A
H9 | Crear punto de rebobinado | P3 | A | A | A | A
