# Memoria del proyecto Expediente AXIOS

**Traductor español → Kethari y Ozh**

**Lenguaje:** Erlang  
**Integrantes:** Gilary Rugeles, Salome Carmona, Alejandra Ortega, Salome Toro, Maria Paz Puerta  
**Duración:** 3 semanas (noviembre de 2026)

---

## Contenido

1. Introducción
2. Arquitectura del traductor
3. Gramáticas (BNF) y representación intermedia
4. Autómata léxico
5. Modelo de datos
6. Generadores y validador
7. Interfaces
8. Pruebas
9. Análisis de errores
10. Limitaciones conocidas
11. Organización del trabajo
12. Declaración del uso de herramientas de IA

---

## 1. Introducción

Axios recibió transmisiones de dos lenguas alienígenas, **Kethari** y **Ozh**, y entregó un *Manual de decodificación v0.7* incompleto. El objetivo del proyecto es un traductor que reciba preguntas en español y las escriba en las dos lenguas, cumpliendo tres condiciones:

1. **Si no hay traducción, se explica por qué.** El sistema nunca inventa una palabra.
2. **No sale nada sin validar.** Cada traducción se vuelve a leer con un validador antes de aprobarla.
3. **Toda palabra está respaldada** por el manual o por una corrección registrada.

Además, el sistema debe incorporar señales y correcciones nuevas **sin recompilar**, y responder qué se envió, cuándo y qué significaba cada palabra en ese momento.

Toda la lógica está escrita desde cero en Erlang, sin librerías de traducción, de procesamiento de lenguaje ni generadores de analizadores (`leex`, `yecc`).

---

## 2. Arquitectura del traductor

La pregunta pasa por ocho fases. Cada fase está en su propio módulo.

```mermaid
flowchart LR
    A[Pregunta en español] --> B[1. Normalizador]
    B --> C[2. Analizador léxico AFD]
    C --> D[3. Corrector]
    D --> E[4. Morfología del verbo]
    E --> F[5. Analizador sintáctico]
    F --> G[6. Representación intermedia]
    G --> H1[7. Generador Kethari]
    G --> H2[7. Generador Ozh]
    H1 --> V1[8. Validador Kethari]
    H2 --> V2[8. Validador Ozh]
    V1 --> R[Resultado + registro en la base]
    V2 --> R
```

| Fase | Módulo | Qué hace |
|---|---|---|
| 1. Normalizador | `normalizador.erl` | Minúsculas, quita tildes y signos, convierte números escritos en letras ("quince" → 15) |
| 2. Analizador léxico | `lexer_es.erl` | Autómata finito que divide el texto en tokens con su posición |
| 3. Corrector | `corrector.erl` | Corrige errores de escritura con la distancia de Levenshtein |
| 4. Morfología | `morfologia.erl` | Obtiene infinitivo, persona, número y tiempo del verbo |
| 5. Analizador sintáctico | `parser_es.erl` | Descendente recursivo; aplica la BNF del español |
| 6. Representación intermedia | `parser_es.erl` | Árbol de la pregunta, independiente de la lengua |
| 7. Generadores | `generador_kethari.erl`, `generador_ozh.erl` | Escriben la frase según las reglas de cada lengua |
| 8. Validador | `validador_alien.erl` | Vuelve a leer la traducción con la gramática de cada lengua |

Otros módulos:

| Módulo | Función |
|---|---|
| `traductor.erl` | Une las fases, aplica las condiciones de Axios y registra cada pregunta |
| `axi_db.erl`, `axi_semillas.erl`, `axi_lexico.erl`, `axi_numeros.erl` | Base de datos, script que la crea, consultas al léxico y números |
| `procesador_senales.erl` | Carga archivos de señales y correcciones |
| `axi_explicar.erl` | Convierte los motivos internos en explicaciones en español |
| `axios.erl` | Interfaz de línea de comandos |
| `axios_gui.erl` | Interfaz gráfica (bonus) |

### Ejemplo completo: «Quince naves llegaron»

| Fase | Salida |
|---|---|
| 1. Normalizador | `15 naves llegaron` |
| 2. Analizador léxico | `{numero,"15",1}`, `{palabra,"naves",4}`, `{palabra,"llegaron",10}` |
| 3. Corrector | Sin cambios |
| 4. Morfología | llegar, tercera persona, plural, pasado |
| 5-6. Árbol | Enunciado; sujeto: nave, plural, cantidad 15; verbo: llegar, pasado |
| 7. Generador Kethari | `ti-pai kumesh vinok` (15 según la tabla, plural `-esh`, pasado `-ok`) |
| 7. Generador Ozh | `ʔoka sur zi ois-ulo gor` (marca de pasado al inicio, verbo, partícula) |
| 8. Validadores | Las dos frases son válidas y coinciden con la pregunta |
| Resultado | **APROBADA** |

---

## 3. Gramáticas (BNF) y representación intermedia

El detalle completo está en `docs/BNF.md`. Cada no terminal corresponde a una función del mismo nombre en el código.

### 3.1 Español (`parser_es.erl`)

```text
<oracion>          ::= [<interrogativo> [<sn_interrogado>]] [<sujeto>] [no] [<clitico>]
                       <grupo_verbal> <postverbales>
<interrogativo>    ::= [a] (que | cuando | donde | cuantos | quien)
<sujeto>           ::= <sintagma_nominal> | <pronombre>
<clitico>          ::= nos | me | te
<grupo_verbal>     ::= <forma_de_ir> a <infinitivo> | <verbo_conjugado>
<postverbales>     ::= ε | <complemento> | <complemento> <complemento>
<complemento>      ::= a <sujeto> | <sujeto>
<sintagma_nominal> ::= [<articulo>] [<posesivo>] [<cantidad>] <sustantivo> [<adjetivo>]
```

Reglas para asignar papeles:
- Un complemento con «a» es objeto.
- Un pronombre después del verbo es sujeto si no hay otro.
- Un sustantivo después de un verbo intransitivo es sujeto ("¿dónde está su planeta?").
- Si no hay sujeto, se deduce de la persona del verbo (decisión 14).

### 3.2 Representación intermedia

Es un mapa de Erlang que no contiene ninguna palabra de Kethari ni de Ozh. «¿Cuándo vendrán ustedes?» queda así:

```erlang
#{tipo => pregunta,
  interrogativo => #{concepto => "cuando", rol => adverbio},
  negacion => false,
  verbo => #{concepto => "venir", tiempo => futuro, persona => tercera, numero => plural},
  sujeto => #{clase => pronombre, concepto => "ustedes", explicito => true},
  objeto => ninguno}
```

Los dos generadores trabajan sobre este mismo árbol. Por eso la IR permite agregar otra lengua sin cambiar el análisis del español.

### 3.3 Kethari y Ozh (`validador_alien.erl`)

```text
<k_oracion>  ::= [<k_interrogativo>] { <k_sintagma> } <k_verbo> [ka]
<k_sintagma> ::= <k_pronombre> | [<k_pronombre>] [<k_numero>] <k_sustantivo>
<k_verbo>    ::= [nu] <raiz_verbal> [ok | ime]

<o_oracion>  ::= [ʔoka | venu] [ne] <o_verbo> <particula> { <o_sintagma> } [<o_interrogativo>]
<o_sintagma> ::= <o_pronombre> | [<o_numero>] <o_sustantivo> [<o_pronombre>]
<o_verbo>    ::= [ʔa] <raiz_verbal>
```

---

## 4. Autómata léxico

El detalle está en `docs/AUTOMATA.md`. Se construyó como en clase: alfabeto, tokens, patrones y autómata.

**M = (Q, Σ, δ, q0, F)**, con Q = {q0, q1, q2, q3, q4}, estado inicial q0 y F = {q1, q2, q3, q4}.

| Token | Patrón | Ejemplo |
|---|---|---|
| palabra | `[a-zA-Záéíóúüñ]+` | `naves` |
| numero | `[0-9]+` | `15` |
| signo | `[?!.,;:¿¡]` | `?` |
| desconocido | cualquier otro carácter | `@` |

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

| δ | letra | dígito | espacio | signo | otro |
|---|---|---|---|---|---|
| → q0 | q1 | q2 | q0 | q3 | q4 |
| \* q1 | q1 | — | — | — | — |
| \* q2 | — | q2 | — | — | — |
| \* q3 | — | — | — | — | — |
| \* q4 | — | — | — | — | — |

Cuando no hay transición, el autómata acepta el token, lo guarda con su posición y vuelve a q0. En el código, la función `transicion/2` es esta tabla.

---

## 5. Modelo de datos

El diagrama completo está en `docs/MODELO_DATOS.md`.

**Decisión (decisión 13):** un solo archivo **DETS** de tipo `bag` (`data/axios.dets`). Cada registro es `{Tipo, Mapa}`. Se eligió DETS porque viene con Erlang y no requiere instalar nada; se descartaron SQLite, que necesita una librería externa, y Mnesia, que requiere más configuración. La base se crea con el script `axi_semillas.erl` (orden `iniciar`) desde los archivos de `data/`.

| Tipo | Contenido |
|---|---|
| `lexico` | Palabra alienígena, significado, categoría, fuente, **desde** y **hasta** |
| `senal` | Día, voz, transcripción, salida del decodificador y verificación |
| `correccion` | Palabra, significado anterior, nuevo, archivo y fecha |
| `pregunta` | Historial: texto, IR, traducciones, estado, explicación y **significados usados** |
| `vocab_es`, `verbo_es`, `morfo`, `numero_es`, `numero_alien`, `regla_alien`, `regla_es` | Catálogos: vocabulario, verbos, reglas y números |

**Versiones del léxico.** Cuando llega `CORRECCION|kethari|teka|tierra|territorio reclamado`, la entrada `teka = tierra` se cierra (`hasta` = fecha de la carga) y se crea `teka = territorio reclamado` (`desde` = esa fecha). Así, `palabra teka en <fecha>` responde qué significaba en ese momento, y cada pregunta del historial guarda los significados con que se tradujo.

Los catálogos no se enlazan por un identificador sino por valor: el lema español («nave», «venir») es la clave común con el campo `significado` del léxico.

---

## 6. Generadores y validador

### 6.1 Reglas que aplican los generadores

| Regla | Kethari | Ozh |
|---|---|---|
| Orden | Sujeto – objeto – verbo | Verbo – partícula – sujeto – objeto |
| Tiempo | Sufijo: `-ok` pasado, `-ime` futuro | Marca al inicio: `ʔoka` pasado, `venu` futuro |
| Negación | Prefijo `nu-` en el verbo | Palabra `ne` delante del verbo |
| Plural | Sufijo `-esh`, también con número | No hay plural |
| Pregunta | Interrogativo al inicio y `ka` al final | Prefijo `ʔa-` en el verbo e interrogativo al final |
| Poseedor | Delante | Detrás |
| Números | Solo la tabla (0 a 5) | Tabla completa (0 a 9) |

Las palabras y las marcas no están en el código: se leen de la base de datos (`data/gramatica_alien.txt`).

### 6.2 Decisiones principales

- **Números (decisión 9):** por indicación del profesor se usa solo la tabla. 15 en Kethari es `ti-pai`; las cantidades con 6, 7, 8 o 9 no se pueden escribir en Kethari y se explica el motivo. Las señales de los días 3, 7 y 10 quedan marcadas como inconsistentes.
- **Partícula de Ozh (decisión 12):** `mar` en preguntas y `zi` en afirmaciones. El validador acepta también `tho`.
- **«Nosotros» (decisión 8):** se genera `anul`; el validador acepta `anul` y `anir`.

### 6.3 Validador independiente (decisión 19)

El validador recibe **solo el texto**, no la representación intermedia. Tiene un analizador léxico y uno sintáctico por lengua. Después, el traductor compara lo que leyó el validador (pregunta, negación y tiempo) con la pregunta original. Rechaza, por ejemplo, `kom vin ka` (sin sujeto), `ra kum vinok` (número sin plural) y `sur shavi` (Ozh sin partícula).

### 6.4 Resultados posibles

| Estado | Significado |
|---|---|
| **Aprobada** | Las dos traducciones existen y pasaron el validador |
| **No aprobada** | Falta una lengua; se explica por qué y no se transmite |
| **Rechazada** | La pregunta en español no se pudo analizar; se explica por qué |

---

## 7. Interfaces

### 7.1 Línea de comandos (`axios.erl`)

| Orden | Qué hace |
|---|---|
| `traducir "<pregunta>"` | Traduce, valida y registra |
| `traducir --traza "<pregunta>"` | Muestra la salida de cada fase |
| `cargar <archivo>` | Incorpora señales y correcciones sin recompilar |
| `historial [desde <fecha>]` | Lista lo traducido, su resultado y los significados usados |
| `palabra <término> [en <fecha>]` | Versiones de una palabra y su significado en una fecha |
| `senales` | Señales guardadas y si son consistentes |
| `iniciar` | Crea la base desde el manual |

### 7.2 Interfaz gráfica (`axios_gui.erl`, bonus)

Ventana hecha con `wx`, la librería gráfica que viene con Erlang. Permite traducir (con o sin traza), buscar palabras con fecha, cargar señales, ver el historial y las señales, y reiniciar la base. No duplica lógica: llama a las mismas órdenes de la línea de comandos.

---

## 8. Pruebas

Se ejecutan con:

```
erl -noshell -pa ebin -eval "todas_las_pruebas:ejecutar()" -s init stop
```

Resultado: **109 pruebas aprobadas**. Usan una base aparte (`data/axios_test.dets`) para no modificar la real.

| Módulo de prueba | Qué prueba |
|---|---|
| `normalizador_tests`, `lexer_tests`, `corrector_tests`, `morfologia_tests`, `morfologia_senales_tests` | Fases 1 a 4 |
| `procesador_senales_tests`, `senales_semana1_tests` | Carga de las señales de la semana 1 |
| `parser_tests` | Analizador sintáctico y representación intermedia |
| `validador_tests` | Acepta las señales del manual y rechaza 15 frases mal formadas |
| `semana2_tests` | Base de datos, corrección de `teka`, versiones, números y corrector |
| `pares_traduccion_tests` | Los 30 pares |

### Los 30 pares

`test/pares_traduccion.txt` tiene 30 frases escritas por el equipo, con un reparto decidido por el equipo: 10 afirmativas, 5 negativas y 15 preguntas. **19 se traducen y 11 no**, y la prueba revisa el resultado, el texto en cada lengua y el motivo que explica el sistema.

| Resultado | Casos | Ejemplos |
|---|---|---|
| Aprobada | 19 | «¿Cuándo vendrán ustedes?» → `kom ulesh vinime ka` / `venu ʔasur mar shavi wem` |
| No aprobada | 6 | «Nosotros esperaremos seis ciclos» (Kethari no tiene la cifra 6) |
| Rechazada | 5 | «¿Cuándo enviaro mensajes?» (error ambiguo: no se adivina) |

---

## 9. Análisis de errores

### 9.1 Errores encontrados al revisar las semanas 1 y 2

| Error | Causa | Corrección | Decisión |
|---|---|---|---|
| «¿Cuándo llegan ustedes?» se traducía como «ustedes **no** llegan» (`ulesh nuvin ka`) | La tilde se rompía en la consola, quedaba «ndo» y el corrector lo cambiaba por «no» | No se corrigen palabras de menos de 4 letras, se desempata con reglas y no se adivina; los argumentos se convierten a Unicode | 18 |
| El léxico se leía del archivo en cada consulta y no tenía versiones | No había base de datos real | Base DETS con `desde` y `hasta` | 13 |
| «Territorio reclamado» estaba escrito a mano en `lexico.txt` | Se anticipaba la corrección de la semana 2 | La corrección se aplica solo al cargar el archivo | 10 |
| Sufijos, partículas y posesivos estaban dentro del código | La rúbrica lo prohíbe | Se movieron a la base de datos | 12, 13 |
| «Van a visitar la tierra» salía sin sujeto | El analizador buscaba palabras sueltas, no seguía la BNF | Analizador descendente recursivo con reglas de papeles | 14 |
| El validador aceptaba `teka dunime ka` (sin sujeto) | Recibía la IR y repetía al generador | Validador independiente que solo lee el texto | 19 |
| El 6 en Kethari salía de una señal (`ti-vo`) | Se mezclaban la tabla y las señales | Solo la tabla, por indicación del profesor | 9 |
| «llegó» se confundía con «llego» | El normalizador quita las tildes | La morfología devuelve todas las lecturas y se elige según el sujeto | 17 |

### 9.2 Errores al integrar en Git

| Error | Causa | Corrección |
|---|---|---|
| 26 pruebas fallaban con `type_mismatch` | Quedaba una `data/axios.dets` creada por el código de la semana 1, con otro formato | Borrar la base vieja; el programa la crea de nuevo |
| Las pruebas se cancelaban | `test/validador_tests` se subió sin la extensión `.erl` | Renombrar el archivo |
| `data/axios_test.dets` aparecía para subirse | No estaba en `.gitignore` | Agregarlo a `.gitignore` |
| El README estaba vacío | No se había completado | README completo en la semana 3 |


### 9.3 Errores encontrados con preguntas nuevas (semana 3)

Se probaron 30 preguntas que el sistema no conocía: 20 salieron bien a la primera.

| Pregunta | Problema | Corrección | Decisión |
|---|---|---|---|
| «¿Ustedes nos escuchan?» | No se reconocía «nos» delante del verbo | Pronombre átono en la gramática | 25 |
| «¿Cuántos años tiene su planeta?» | Dos complementos se tomaban como objeto | El sustantivo de «cuántos» es el objeto y lo demás el sujeto | 27 |
| «¿Ustedes vienen en paz?», «¿Por qué vinieron?», «Queremos paz y agua» | Se decía "palabra desconocida" | Se explica que el manual no tiene preposiciones, conjunciones ni «por qué» | 26 |

---

## 10. Limitaciones conocidas

- **El manual no tiene preposiciones, conjunciones ni varios verbos** («tener», «hacer», «haber»). Las frases que los usan no se traducen; el sistema explica el motivo.
- **«los» y «las» delante del verbo** no se tratan como pronombres, porque se confunden con los artículos.
- **Preguntas sin signos y sin palabra interrogativa** («ustedes quieren paz») se toman como afirmaciones, salvo que el sujeto vaya después del verbo.
- **La partícula de Ozh** es una decisión del equipo (`mar` / `zi`), porque el manual no la define. Las señales usan también `tho`.
- **Números de Kethari:** por indicación del profesor se usa la tabla. El equipo notó que las señales de los días 3, 7 y 10 coincidirían si Kethari contara en base 6 (`ra-sel` = 15, `ti-vo` = 6, `mok-ra` = 26), pero esa hipótesis no está en el manual y se descartó.
- **Sujeto omitido en tercera persona** y **«su»** se entienden como *ustedes*, porque las preguntas van dirigidas a ellos (decisiones 14 y 15).

---

## 11. Organización del trabajo

El proyecto se desarrolló en GitHub con la rama `develop` para integrar y `main` para la versión final. Cada integrante trabajó en ramas propias (`feature/…` en la semana 1, `fix/semana2-…` en la semana 2 y `fix/semana3-…` en la semana 3) y unió su trabajo mediante Pull Requests.

| Integrante | Semana 1 | Semana 2 | Semana 3 |
|---|---|---|---|
| Gilary | Normalizador y analizador léxico | Base de datos y autómata con tabla de transiciones | README, bitácora, memoria y release |
| Maria Paz | Corrector | Generador Ozh, corrector seguro y explicaciones | Vocabulario y explicaciones de palabras sin equivalente |
| Aleja | Morfología | Generador Kethari y morfología con lecturas ambiguas | Verbo «haber» |
| Salo T | Procesamiento de señales | Analizador sintáctico, números y carga de señales | Correcciones del analizador con preguntas nuevas |
| Salo C | Pruebas EUnit | Validador, interfaz de comandos y pruebas | Interfaz gráfica y los 30 pares |

Las decisiones de cada semana están en `docs/BITACORA_DECISIONES_AXIOS_SEMANA1.md`, `…SEMANA2.md` y `…SEMANA3.md` (decisiones 1 a 29).

---

## 12. Declaración del uso de herramientas de IA

El equipo usó **Claude** como herramienta de apoyo, principalmente en las semanas 2 y 3. Pedimos esta ayuda porque **no teníamos un gran conocimiento de Erlang** al iniciar el proyecto.

La usamos para:

- **Documentación en Markdown:** redactar y organizar el README, las bitácoras, la BNF, el autómata, el modelo de datos y esta memoria.
- **Explicaciones:** entender conceptos del curso (autómatas, gramáticas BNF, analizador descendente recursivo, representación intermedia) y el funcionamiento de cada módulo.
- **Base de datos:** explicación y ayuda para diseñar e implementar la base DETS con versiones del léxico, la carga de señales y el historial.
- **Interfaz gráfica:** ayuda para construir la ventana con `wx`, la librería gráfica de Erlang.
- **Código en Erlang:** revisar los módulos, encontrar errores (por ejemplo, el del corrector que convertía «ndo» en «no») y proponer correcciones, ya que el lenguaje era nuevo para el equipo.

**Lo que hizo el equipo:**

- Formular las preguntas al profesor y aplicar sus respuestas.
- Tomar las decisiones registradas en las bitácoras: reparto de tareas, orden de integración, partícula de Ozh, reparto de los 30 pares y qué casos incluir.
- Revisar, probar y adaptar en sus propios computadores el código y la documentación.
- Integrar el trabajo en Git, resolver los problemas de integración y ejecutar las pruebas.