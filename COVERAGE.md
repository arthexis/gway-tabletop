# Capability matrix v1 / 72

Frozen baseline 56e81b1. Each row weighs one. A = extension, I = implemented, S = implemented plus a positive simulated provider assertion. Branch S marks require green CI before acceptance. Physical acceptance requires an authorized TTS session and actor, effect and audience evidence. No such credit in this change.

Baseline 33/72 implemented (46%), 21/72 simulated (29%), 0/72 physical. P0 candidate 40/72 implemented (56%), 30/72 simulated (42%), 0/72 physical. B3 and E1 now have explicit provider evidence. S measures the provider contract only. Lua doubles independently exercise behavior. E2 is a local host binding for a trusted single operator, never an assertion about the Remote caller’s Steam identity.

See [protocol and acceptance](LAB.md), [provider tests](tests/test_lab.py), [Lua doubles](tests/lab.lua), [legacy suite](tests/test_mcp.py) and [copy lifecycle](tests/test_lifecycle.py). P0/P1 on an existing feature is a verification priority.

ID | Intent | Priority | Baseline | P0
---|---|---|---|---
A1 | Sondear el editor | P0 | S | S
A2 | Comprobar el puente Lua | P0 | S | S
A3 | Consultar permiso Utility | P0 | S | S
A4 | Observar un guardado | P0 | S | S
A5 | Verificar copia nueva | P0 | S | S
A6 | Evaluar recarga | P0 | S | S
A7 | Solicitar recarga única | P0 | S | S
A8 | Negociar capacidades | P0 | A | S
A9 | Restaurar estado lógico | P1 | A | A
B1 | Contar objetos públicos | P1 | S | S
B2 | Leer turno nativo | P1 | S | S
B3 | Consultar mesa de póker | P0 | I | S
B4 | Listar mazos activos | P1 | I | I
B5 | Inspeccionar un mazo | P1 | S | S
B6 | Consultar orden secreto | P2 | S | S
B7 | Leer cambios recientes | P0 | S | S
B8 | Diagnosticar sincronía | P1 | S | S
B9 | Reanudar con cursor | P0 | A | S
C1 | Barajar | P1 | I | I
C2 | Cortar el mazo | P1 | I | I
C3 | Robar a la mesa | P1 | I | I
C4 | Repartir a un asiento | P0 | S | S
C5 | Mover carta suelta | P1 | I | I
C6 | Voltear carta | P1 | I | I
C7 | Recoger cartas activas | P1 | I | I
C8 | Unir una pila elegida | P0 | A | S
C9 | Extraer de contenedor | P1 | A | A
D1 | Inspeccionar figura | P1 | S | S
D2 | Resaltar figura | P1 | S | S
D3 | Resolver selección pública | P0 | A | S
D4 | Inspeccionar zona | P0 | A | S
D5 | Trasladar pieza | P1 | A | A
D6 | Rotar pieza | P1 | A | A
D7 | Depositar en zona | P1 | A | A
D8 | Bloquear una pieza | P2 | A | A
D9 | Lanzar dado | P2 | A | A
E1 | Consultar mano permitida | P0 | I | S
E2 | Vincular actor y asiento | P0 | A | S
E3 | Comprobar audiencia | P0 | A | S
E4 | Jugar desde una mano | P1 | A | A
E5 | Recibir elección local | P1 | A | A
E6 | Gestionar zonas de mano | P2 | A | A
E7 | Señalar punto | P2 | A | A
E8 | Orientar cámara | P2 | A | A
E9 | Cambiar turno nativo | P2 | A | A
F1 | Leer reglas públicas | P1 | S | S
F2 | Actualizar reglas públicas | P1 | S | S
F3 | Anunciar a la mesa | P1 | S | S
F4 | Notificar en privado | P1 | A | A
F5 | Gestionar nota restringida | P2 | A | A
F6 | Abrir o cerrar inspector | P1 | A | A
F7 | Pedir confirmación | P1 | A | A
F8 | Mostrar marcador | P2 | A | A
F9 | Anotar el tablero | P2 | A | A
G1 | Consultar duelo de póker | P1 | S | S
G2 | Cambiar o conservar | P1 | S | S
G3 | Consultar partida Masters | P1 | I | I
G4 | Leer mano de Masters | P1 | I | I
G5 | Ejecutar jugada Masters | P1 | I | I
G6 | Listar acciones legales | P1 | A | A
G7 | Previsualizar una acción | P1 | A | A
G8 | Ejecutar Pase o Suerte | P1 | A | A
G9 | Arbitrar acción nativa | P2 | A | A
H1 | Crear pieza de plantilla | P2 | A | A
H2 | Retirar pieza creada | P2 | A | A
H3 | Actualizar contador | P2 | A | A
H4 | Gestionar reloj | P2 | A | A
H5 | Ajustar cuadrícula | P3 | A | A
H6 | Cambiar ambiente visual | P3 | A | A
H7 | Configurar física | P3 | A | A
H8 | Consultar servicio externo | P3 | A | A
H9 | Crear punto de rebobinado | P3 | A | A
