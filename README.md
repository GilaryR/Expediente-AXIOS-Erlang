# Expediente AXIOS: traductor español → Kethari y Ozh

Traductor escrito en Erlang que recibe preguntas en español y las traduce a Kethari y a Ozh siguiendo el *Manual de decodificación v0.7*. Toda la lógica está hecha desde cero: no usa librerías de traducción, de PLN ni generadores de analizadores.

**Integrantes:** Gilary Rugeles, Salome Carmona, Alejandra Ortega, Salome Toro, Maria Paz Puerta.

## Requisitos

- Erlang/OTP 25 o superior, con `erl` y `erlc` en el PATH. En Windows, el instalador oficial ya incluye `wx` (necesario para la interfaz gráfica).
- Nada más: la base de datos es DETS, que viene con Erlang.

Todos los comandos se escriben en la consola de Windows (`cmd`), desde la carpeta del proyecto.

## 1. Compilar

```
if not exist ebin mkdir ebin
for %f in (src\*.erl test\*.erl) do erlc -o ebin "%f"
```

## 2. Crear la base de datos y cargar las señales

```
chcp 65001
erl +pc unicode -noshell -pa ebin -s axios main -extra iniciar
erl +pc unicode -noshell -pa ebin -s axios main -extra cargar data/senales_semana1.txt
erl +pc unicode -noshell -pa ebin -s axios main -extra cargar data/senales_semana2.txt
```

`iniciar` crea `data/axios.dets` desde los archivos de `data/` (manual v0.7). `cargar` incorpora señales y correcciones **sin recompilar**.

Si aparece el error `type_mismatch`, borre la base vieja con `del data\axios.dets` y repita este paso.

## 3. Interfaz de línea de comandos

Forma general:

```
erl +pc unicode -noshell -pa ebin -s axios main -extra <orden>
```

| Orden | Qué hace |
|---|---|
| `traducir "<pregunta>"` | Traduce a Kethari y Ozh, valida y registra todo |
| `traducir --traza "<pregunta>"` | Igual, mostrando la salida de cada fase |
| `cargar <archivo>` | Incorpora un archivo de señales o correcciones |
| `historial [desde AAAA-MM-DD]` | Lista lo traducido, su resultado y los significados usados |
| `palabra <término> [en AAAA-MM-DD]` | Versiones de una palabra y su significado en una fecha |
| `senales` | Lista las señales guardadas y si son consistentes |
| `iniciar` | Vuelve a crear la base desde el manual (borra todo) |

Ejemplos:

```
erl +pc unicode -noshell -pa ebin -s axios main -extra traducir "¿Cuándo vendrán ustedes?"
erl +pc unicode -noshell -pa ebin -s axios main -extra traducir --traza "Quince naves llegaron"
erl +pc unicode -noshell -pa ebin -s axios main -extra palabra teka
erl +pc unicode -noshell -pa ebin -s axios main -extra historial
```

También se puede usar desde la consola de Erlang (`erl +pc unicode -pa ebin`):

```erlang
axios:ejecutar(["traducir", "¿Cuándo llegan?"]).
```

## 4. Interfaz gráfica

```
erl -noshell -pa ebin -s axios_gui main
```

Se abre una ventana para escribir la pregunta, traducir (con o sin traza), buscar una palabra (con fecha opcional), cargar archivos de señales, ver el historial y las señales, y reiniciar la base. Usa las mismas órdenes que la interfaz de comandos.

## 5. Pruebas automáticas

```
erl -noshell -pa ebin -eval "todas_las_pruebas:ejecutar()" -s init stop
```

Resultado esperado: `All 109 tests passed.`

Las pruebas usan una base aparte (`data/axios_test.dets`) y no tocan la real. Incluyen los **30 pares** de `test/pares_traduccion.txt` (10 afirmativas, 5 negativas, 15 preguntas): 19 frases que se traducen y 11 que no, con el motivo que debe explicar el sistema.

## 6. Fases del traductor

| Fase | Módulo | Documento |
|---|---|---|
| 1. Normalizador | `src/normalizador.erl` | |
| 2. Analizador léxico (AFD) | `src/lexer_es.erl` | `docs/AUTOMATA.md` |
| 3. Corrector (Levenshtein) | `src/corrector.erl` | |
| 4. Morfología del verbo | `src/morfologia.erl` | |
| 5. Analizador sintáctico descendente recursivo | `src/parser_es.erl` | `docs/BNF.md` |
| 6. Representación intermedia | la produce `parser_es` | `docs/BNF.md` |
| 7. Generadores | `src/generador_kethari.erl`, `src/generador_ozh.erl` | |
| 8. Validador | `src/validador_alien.erl` | `docs/BNF.md` |
| Une las fases | `src/traductor.erl` | |
| Base de datos | `src/axi_db.erl`, `src/axi_semillas.erl`, `src/axi_lexico.erl` | `docs/MODELO_DATOS.md` |
| Señales y correcciones | `src/procesador_senales.erl` | |
| Interfaz de comandos | `src/axios.erl` | |
| Interfaz gráfica | `src/axios_gui.erl` | |

## 7. Estructura

```
src/     código fuente
test/    pruebas EUnit y los 30 pares
data/    manual v0.7 (semillas de la base) y archivos de señales
docs/    BNF, autómata, modelo de datos y bitácoras
```

El léxico y las reglas no están en el código: viven en la base de datos, que se crea desde `data/`.
