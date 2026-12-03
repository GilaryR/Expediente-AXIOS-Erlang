# BITÁCORA DE DECISIONES

## Proyecto: Expediente AXIOS

**Lenguaje:** Erlang  
**Semana:** 2 de 3  
**Integrantes:** Gilary Rugeles, Salome Carmona, Alejandra Ortega, Salome Toro, Maria Paz Puerta

En la semana 2 se recibió el archivo `data/senales_semana2.txt`, con nuevas señales y una corrección del manual. El equipo terminó el analizador sintáctico, la representación intermedia, los generadores de Kethari y Ozh, el validador, la base de datos con versiones del léxico, la interfaz de comandos y las pruebas automáticas.

Todas las pruebas se ejecutan con:

```
for %f in (src\*.erl test\*.erl) do erlc -o ebin "%f"
erl -noshell -pa ebin -eval "todas_las_pruebas:ejecutar()" -s init stop
```

Resultado al cierre de la semana: **109 pruebas aprobadas.**

---

### DECISIÓN 8. «Nosotros» en Kethari: `anul` y `anir`

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Aleja.

**Problema:** El manual da dos palabras para «nosotros» y no explica cuándo se usa cada una.

**Alternativas consideradas:**

- Usar `anir` en pasado y `anul` en presente y futuro, como parece en las señales.
- Usar siempre una sola forma.

**Decisión:** Según el profesor se puede usar cualquiera. El generador usa `anul` (la primera del manual) y el validador acepta las dos. En `data/lexico.txt` quedan juntas: `nosotros|anul,anir|ʔenka|pronombre`. Se descartó la regla por tiempo porque no está en el manual.

**Prueba:** `semana2_tests:anul_y_anir_son_validos`.

**Resultado:** «Nosotros queremos paz» se traduce como `anul parn thal`, y la señal `anir ombraesh salok` se acepta como válida.

---

### DECISIÓN 9. Números de Kethari: solo la tabla del manual

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Salo T.

**Problema:** La tabla de Kethari solo tiene cifras de 0 a 5. Las señales usan `ra-sel` para 15, `ti-vo` para 6 y `mok-ra` para 26, que no coinciden con la tabla (23, 10 y 42).

**Alternativas consideradas:**

- Usar la tabla, encadenando cifras como dice el manual.
- Tomar los números de las señales.
- Interpretar Kethari en base 6 (con esa lectura las tres señales coinciden).

**Decisión:** Por indicación del profesor se usa solo la tabla. Se quitó `ti-vo` de `data/numeros_alien.txt`. Una cantidad con las cifras 6, 7, 8 o 9 no se puede escribir en Kethari y el sistema lo explica. Al cargar, las señales con números que no coinciden se guardan, pero quedan marcadas como inconsistentes.

**Prueba:** `semana2_tests:numeros_segun_tabla`, `semana2_tests:kethari_no_tiene_seis`, `semana2_tests:senales_con_numeros_inconsistentes`.

**Resultado:** 15 en Kethari es `ti-pai`. Las señales de los días 3, 7 y 10 quedan marcadas como inconsistentes. «Esperaremos seis ciclos» no se aprueba porque Kethari no tiene la cifra 6.

---

### DECISIÓN 10. Corrección de `teka` y palabras sin equivalente

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Gilary.

**Problema:** El archivo de la semana 2 trae `CORRECCION|kethari|teka|tierra|territorio reclamado`. En la versión anterior, «territorio reclamado» estaba escrito a mano en `lexico.txt`, así que el sistema "sabía" la corrección antes de cargarla.

**Alternativas consideradas:**

- Dejar las filas escritas a mano.
- Aplicar la corrección solo al cargar el archivo, guardando las dos versiones.

**Decisión:** Se quitaron las filas escritas a mano. Al cargar el archivo, la entrada `teka = tierra` se cierra con la fecha de la carga y se crea `teka = territorio reclamado`. Después de la corrección, «tierra» no tiene palabra en Kethari (en Ozh sigue siendo `mak`), y «territorio reclamado» no tiene palabra en Ozh. En los dos casos el sistema explica el motivo.

**Prueba:** `semana2_tests:correccion_cambia_la_traduccion`, `semana2_tests:teka_no_tiene_equivalente_ozh`.

**Resultado:** «Ellos visitaron la tierra» se traducía como `iresh teka dunok` antes de la corrección; después no se aprueba y se explica que `teka` cambió de significado. «Ellos no quieren territorios reclamados» da `iresh tekaesh nuthal`.

---

### DECISIÓN 11. Qué se guarda al cargar señales

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Salo T.

**Problema:** No estaba claro si al cargar una señal se debían deducir palabras nuevas.

**Alternativas consideradas:**

- Sacar equivalencias palabra por palabra de cada señal.
- Guardar solo la señal y aplicar las correcciones.

**Decisión:** Según el profesor se guarda solo la señal (día, voz, transcripción, salida, archivo y fecha) y se aplican las correcciones. Cada señal se revisa con el validador y con la tabla de números, y el resultado queda en el campo `verificacion`. Cargar dos veces el mismo archivo no duplica nada.

**Prueba:** `semana2_tests:carga_archivo_semana2`, `semana2_tests:importacion_idempotente`.

**Resultado:** Se cargan las 6 señales de la semana 2 y la corrección. Al cargar de nuevo el mismo archivo aparece «ya estaba aplicada» y el total sigue en 21 señales.

---

### DECISIÓN 12. Partícula de Ozh después del verbo

**Fecha:** 24 de noviembre de 2026.

**Responsable:** Maria Paz.

**Problema:** Toda oración Ozh lleva `zi` (lo vimos), `mar` (nos lo dijeron) o `tho` (lo deducimos) después del verbo. El manual no dice cuál usar en las frases que enviamos, y el profesor aún no responde. La versión anterior ponía siempre `tho`.

**Alternativas consideradas:**

- Usar siempre `tho`.
- Usar `mar` en preguntas y `zi` en afirmaciones.
- Pedir la partícula al usuario.

**Decisión provisional:** Preguntas con `mar`, que es la que aparece en la pregunta del día 5. Afirmaciones con `zi`, porque lo que decimos lo sabemos de primera mano. La elección está en `data/gramatica_alien.txt` y no en el código: si el profesor responde otra cosa, se cambia ese archivo y se ejecuta `iniciar`, sin recompilar.

**Prueba:** Los 30 pares de `test/pares_traduccion.txt`.

**Resultado:** «¿Cuándo vendrán ustedes?» da `venu ʔasur mar shavi wem` y «Nosotros queremos paz» da `lom zi ʔenka ilu`.

---

### DECISIÓN 13. Diseño de la base de datos

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Gilary.

**Problema:** La versión anterior leía el léxico de `data/lexico.txt` en cada consulta, no guardaba el historial completo y no podía responder qué significaba una palabra en una fecha.

**Alternativas consideradas:**

- SQLite, que necesita una librería externa para Erlang.
- Mnesia, que requiere más configuración de la necesaria.
- Un archivo DETS, que viene incluido con Erlang.

**Decisión:** Un solo archivo DETS de tipo `bag` (`data/axios.dets`), con registros `{Tipo, Mapa}`. `src/axi_semillas.erl` es el script que crea la base desde los archivos de `data/`. Cada entrada del léxico tiene `desde` y `hasta` para guardar sus versiones. El diagrama está en `docs/MODELO_DATOS.md`.

**Prueba:** `semana2_tests:version_del_lexico_por_fecha`, `semana2_tests:historial_registra_todo`, `semana2_tests:pregunta_rechazada_tambien_se_registra`.

**Resultado:** `palabra teka` muestra las dos versiones con sus fechas. Toda pregunta queda registrada, aunque no se pueda traducir, junto con los significados que se usaron.

---

### DECISIÓN 14. Sujeto omitido en tercera persona

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Salo T.

**Problema:** En «¿Cuándo llegan?» el verbo está en tercera persona del plural, que puede ser *ellos* o *ustedes*. Kethari y Ozh exigen que el sujeto aparezca siempre.

**Alternativas consideradas:**

- Entender *ellos*.
- Entender *ustedes*.
- Rechazar la pregunta.

**Decisión:** Como las preguntas de los gobiernos van dirigidas a ellos, la tercera persona sin sujeto se entiende como *usted* o *ustedes*. La regla está en `data/reglas_es.txt`.

**Prueba:** `parser_tests:sujeto_omitido`.

**Resultado:** «¿Cuándo llegan?» da `kom ulesh vin ka` / `ʔasur mar shavi wem`.

---

### DECISIÓN 15. Posesivo «su»

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Salo T.

**Problema:** «su planeta» puede ser de él, de ella, de ellos, de usted o de ustedes.

**Alternativas consideradas:**

- Entender «de él».
- Entender «de ustedes».

**Decisión:** Por la misma razón de la decisión 15, «su» y «sus» se entienden como *de ustedes*. Está en `data/vocabulario_es.txt` (`su|posesivo|ustedes`).

**Prueba:** Par «Vamos a visitar su planeta.» en `test/pares_traduccion.txt`.

**Resultado:** «¿Dónde está su planeta?» da `dor ulesh vael mi ka` / `ʔaha mar thüm shavi wor`.

---

### DECISIÓN 16. Preguntas sin signos de interrogación

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Salo T.

**Problema:** Muchas preguntas llegan sin `¿?`, y el normalizador quita los signos.

**Alternativas consideradas:**

- Considerar pregunta solo si trae signos.
- Usar también la palabra interrogativa y el orden de la frase.

**Decisión:** Es pregunta si el texto original trae `¿` o `?` (el autómata léxico se aplica también al texto original), si tiene palabra interrogativa o si el pronombre sujeto va después del verbo. Una frase sin ninguna de estas señales se trata como afirmación.

**Prueba:** `parser_tests:pregunta_sin_signos_por_inversion`.

**Resultado:** «cuantos ciclos esperan» y «quieren ustedes paz» se reconocen como preguntas; «ustedes quieren paz» como afirmación.

---

### DECISIÓN 17. Formas verbales que se confunden al quitar tildes

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Aleja.

**Problema:** Al quitar las tildes, «llegó» queda igual a «llego» y «envió» igual a «envío», y cambian la persona y el tiempo.

**Alternativas consideradas:**

- Tomar siempre la primera lectura.
- Devolver todas las lecturas y elegir según el sujeto.

**Decisión:** La morfología devuelve todas las lecturas (`morfologia:analizar_todas/1`) y el analizador sintáctico elige la que concuerda con el sujeto.

**Prueba:** `parser_tests:forma_ambigua_elige_por_sujeto`.

**Resultado:** «yo llego» queda en presente y «¿quién llegó?» en pasado: `sem vinok ka`.

---

### DECISIÓN 18. El corrector no debe cambiar el sentido

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Maria Paz.

**Problema:** Con la versión anterior, «¿Cuándo llegan ustedes?» escrito desde la consola se traducía como «ustedes **no** llegan» (`ulesh nuvin ka`): la tilde se rompía, quedaba «ndo» y el corrector lo cambiaba por «no».

**Alternativas consideradas:**

- Mantener el corrector como estaba.
- Limitar qué palabras se corrigen y no adivinar cuando hay empate.

**Decisión:**

- Las palabras de menos de 4 letras no se corrigen.
- Una palabra es válida si está en el vocabulario o si la morfología la reconoce, y las válidas nunca se cambian.
- En caso de empate, se prefiere la candidata que termina con la misma letra («llegn» → «llegan») y luego la del mismo largo («navez» → «naves»). Si el empate continúa, no se adivina y se explica («enviaro» podría ser «enviar» o «enviaron»).
- La interfaz convierte los argumentos a Unicode antes de traducir.

**Prueba:** `semana2_tests:corrector_no_altera_palabras_validas`, `semana2_tests:corrector_corrige_errores`, `semana2_tests:corrector_no_adivina_empates`.

**Resultado:** «¿Cuándo llegan ustedes?» da `kom ulesh vin ka` y «¿Cuándo vendrán sus navez?» se corrige a «naves».

---

### DECISIÓN 19. Validador independiente del generador

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Salo C.

**Problema:** La versión anterior del validador recibía la representación intermedia, así que en parte repetía lo que hizo el generador, y aceptaba frases sin sujeto como `teka dunime ka`.

**Alternativas consideradas:**

- Validar a partir de la representación intermedia.
- Validar solo el texto, con un analizador léxico y uno sintáctico por lengua.

**Decisión:** El validador recibe solo el texto y lo analiza con la gramática de cada lengua (`docs/BNF.md`). Después el traductor compara lo que leyó el validador (pregunta, negación y tiempo) con la pregunta original; si no coinciden, no se aprueba.

**Prueba:** `validador_tests` acepta las señales del manual y rechaza 15 frases mal formadas.

**Resultado:** `kom vin ka` (sin sujeto), `ra kum vinok` (número sin plural) y `sur shavi` (Ozh sin partícula) se rechazan.

---

### DECISIÓN 20. Orden de poseedor y número en el mismo sintagma

**Fecha:** 23 de noviembre de 2026.

**Responsables:** Aleja y Maria Paz.

**Problema:** El manual dice dónde van el poseedor y el número, pero no qué pasa si aparecen juntos.

**Alternativas consideradas:**

- Poner primero el número.
- Respetar las dos reglas del manual: en Kethari el poseedor va delante; en Ozh, detrás.

**Decisión:** Kethari: poseedor, número, sustantivo. Ozh: número, sustantivo, poseedor.

**Prueba:** `semana2_tests:poseedor_y_numero_juntos`.

**Resultado:** «Nuestras dos naves llegaron» da `anul ra kumesh vinok` / `ʔoka sur zi dav gor ʔenka`.

---

### DECISIÓN 21. Autómata léxico con estados y tabla de transiciones

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Gilary.

**Problema:** El analizador léxico de la semana 1 funcionaba, pero en el código no se veían los estados del autómata, y la rúbrica pide un AFD propio.

**Alternativas consideradas:**

- Dejar el analizador como estaba.
- Reescribirlo con estados explícitos y una función de transición, siguiendo lo visto en clase (alfabeto, tokens, patrones y autómata).

**Decisión:** `src/lexer_es.erl` se reescribió como el autómata M = (Q, Σ, δ, q0, F), con Q = {q0, q1, q2, q3, q4} y F = {q1, q2, q3, q4}. La función `transicion/2` es la tabla δ. `docs/AUTOMATA.md` tiene el alfabeto, los tokens con sus patrones, el diagrama en Mermaid, la tabla δ y un ejemplo con posiciones.

**Prueba:** `lexer_tests` (8 pruebas de la semana 1).

**Resultado:** Los tokens son los mismos de la semana 1 y las pruebas siguen pasando. Por ejemplo, «¿Cuándo llegan 15 naves?» da `{signo,"¿",1}`, `{palabra,"Cuándo",2}`, `{palabra,"llegan",9}`, `{numero,"15",16}`, `{palabra,"naves",19}`, `{signo,"?",24}`.

---

### DECISIÓN 22. Interfaz de comandos

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Salo C.

**Problema:** La versión anterior imprimía los resultados como datos internos de Erlang, no tenía modo traza y el historial no mostraba qué significaba cada palabra al traducir.

**Alternativas consideradas:**

- Mostrar los datos internos.
- Mostrar resultados legibles y agregar las órdenes que pide la sección 5.6.

**Decisión:** `src/axios.erl` tiene las órdenes `iniciar`, `traducir [--traza]`, `cargar`, `historial [desde <fecha>]`, `palabra <término> [en <fecha>]` y `senales`. Se pueden usar desde la consola de Erlang con `axios:ejecutar([...])`.

**Prueba:** Pruebas manuales con las órdenes (sección de comandos del README) y `semana2_tests:historial_registra_todo`.

**Resultado:** `traducir --traza` muestra las 8 fases; `historial` muestra el estado y los significados usados; `palabra teka` muestra sus dos versiones.

---

### DECISIÓN 23. Pruebas automáticas y los 30 pares

**Fecha:** 23 de noviembre de 2026.

**Responsable:** Salo C.

**Problema:** La sección 5.7 pide que el equipo entregue al menos 30 pares de pregunta y traducción esperada, con pruebas automáticas. Además, las pruebas modificaban la base de datos real.

**Alternativas consideradas:**

- Usar solo preguntas o también afirmativas y negativas.
- Probar sobre la base real o usar una base de pruebas aparte.

**Decisión:**

- El equipo escribió 30 frases propias en `test/pares_traduccion.txt`, 10 afirmativas, 5 negativas y 15 preguntas. La traducción esperada de cada frase se obtuvo aplicando las reglas del manual v0.7, y varias coinciden con señales reales (por ejemplo, «¿Cuándo vendrán ustedes?» = `kom ulesh vinime ka`, señal del día 5).
- `test/pares_traduccion_tests.erl` revisa que cada frase salga aprobada y con el texto esperado en las dos lenguas.
- `test/prueba_util.erl` hace que las pruebas usen `data/axios_test.dets` y no la base real.
- `test/todas_las_pruebas.erl` ejecuta todo con un solo comando.

**Prueba:** `pares_traduccion_tests:reparto_test` (comprueba que son 30 y el reparto 10/5/15) y las 30 pruebas de los pares.

**Resultado:** Las 109 pruebas pasan, incluidos los 30 pares.

---


## Pendientes para la semana 3

- Completar el `README.md` con la instalación, la compilación y las órdenes.
- Probar con preguntas nuevas y registrar los errores en la bitácora de la semana 3.
- Memoria final: BNF, autómata, modelo de datos, análisis de errores y declaración del uso de IA.
- Release de `develop` a `main`.
