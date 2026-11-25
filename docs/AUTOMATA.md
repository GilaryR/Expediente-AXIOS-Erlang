# Autómata léxico del español

Archivo: `src/lexer_es.erl`

El analizador léxico es la fase 2 del traductor. Lee la pregunta carácter por carácter y la divide en **tokens con su posición**. Es un **autómata finito determinista (AFD)** escrito a mano.

## 1. Alfabeto (Σ)

| Clase | Caracteres |
|---|---|
| letra | a-z, A-Z, á é í ó ú ü ñ |
| dígito | 0-9 |
| espacio | espacio, tabulación, salto de línea |
| signo | ? ! . , ; : ¿ ¡ |
| otro | cualquier otro carácter |

## 2. Tokens y patrones

| Token | Patrón | Ejemplo de lexema |
|---|---|---|
| palabra | `[a-zA-Záéíóúüñ]+` | `naves` |
| numero | `[0-9]+` | `15` |
| signo | `[?!.,;:¿¡]` | `?` |
| desconocido | cualquier otro carácter | `@` |

Los espacios separan tokens y no producen ninguno.

## 3. Autómata

**M = (Q, Σ, δ, q0, F)**

- Q = {q0, q1, q2, q3, q4}
- Estado inicial: q0
- Estados de aceptación: F = {q1, q2, q3, q4}

| Estado | Significado |
|---|---|
| q0 | inicio |
| q1 | palabra |
| q2 | número |
| q3 | signo |
| q4 | desconocido |

```mermaid
stateDiagram-v2
    [*] --> q0
    q0 --> q0: espacio
    q0 --> q1: letra
    q1 --> q1: letra
    q0 --> q2: dígito
    q2 --> q2: dígito
    q0 --> q3: signo
    q0 --> q4: otro
    q1 --> [*]
    q2 --> [*]
    q3 --> [*]
    q4 --> [*]
```

### Tabla de transiciones (δ)

| δ | letra | dígito | espacio | signo | otro |
|---|---|---|---|---|---|
| → q0 | q1 | q2 | q0 | q3 | q4 |
| \* q1 | q1 | — | — | — | — |
| \* q2 | — | q2 | — | — | — |
| \* q3 | — | — | — | — | — |
| \* q4 | — | — | — | — | — |

→ estado inicial · \* estado de aceptación · — sin transición: se acepta el token, se guarda con su posición y se vuelve a q0 con el mismo carácter.

## 4. Ejemplo

Entrada: `¿Cuándo llegan 15 naves?`

| Lexema | Token | Posición |
|---|---|---|
| ¿ | signo | 1 |
| Cuándo | palabra | 2 |
| llegan | palabra | 9 |
| 15 | numero | 16 |
| naves | palabra | 19 |
| ? | signo | 24 |

```erlang
lexer_es:analizar("¿Cuándo llegan 15 naves?").
{ok,[{signo,"¿",1},{palabra,"Cuándo",2},{palabra,"llegan",9},
     {numero,"15",16},{palabra,"naves",19},{signo,"?",24}]}
```

## 5. En el código

| Función | Qué hace |
|---|---|
| `clase/1` | Dice a qué clase de Σ pertenece cada carácter |
| `transicion/2` | Es la tabla δ |
| `afd/6` | Recorre la entrada guardando el estado y la posición |
| `cerrar/4` | Guarda el token cuando no hay transición |

En el traductor, el AFD se aplica al texto normalizado (para obtener las palabras) y al texto original (para saber si traía `¿` o `?`).