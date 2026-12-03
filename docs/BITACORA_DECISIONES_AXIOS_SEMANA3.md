# BITÁCORA DE DECISIONES

## Proyecto: Expediente AXIOS

**Lenguaje:** Erlang  
**Semana:** 3 de 3  
**Integrantes:** Gilary Rugeles, Salome Carmona, Alejandra Ortega, Salome Toro, Maria Paz Puerta

En la semana 3 el equipo probó el traductor con preguntas nuevas, como las que usará el profesor en la sustentación, y corrigió los fallos encontrados. También rehízo los 30 pares para que muestren casos que se traducen y casos que no, agregó la interfaz gráfica (bonus) y completó el README.

Todas las pruebas se ejecutan con:

```
for %f in (src\*.erl test\*.erl) do erlc -o ebin "%f"
erl -noshell -pa ebin -eval "todas_las_pruebas:ejecutar()" -s init stop
```

Resultado al cierre de la semana: **109 pruebas aprobadas.**

---

### DECISIÓN 24. Los 30 pares muestran también lo que no se traduce

**Fecha:** 27 de noviembre de 2026.

**Responsable:** Salo C.

**Problema:** Los 30 pares solo tenían frases que se traducían bien, así que no mostraban cómo responde el sistema cuando no puede traducir.

**Alternativas consideradas:**

- Dejar solo casos aprobados.
- Mezclar casos aprobados, no aprobados y rechazados, y revisar también el motivo.

**Decisión:** El equipo mantuvo su reparto de 10 afirmativas, 5 negativas y 15 preguntas. Ahora 19 frases se traducen y 11 no (6 no aprobadas y 5 rechazadas). Cada línea de `test/pares_traduccion.txt` indica el resultado esperado, el texto en cada lengua, el motivo que debe dar el sistema y qué demuestra el caso. `test/pares_traduccion_tests.erl` se adaptó a ese formato.

**Prueba:** `pares_traduccion_tests` (30 casos y `reparto_test`).

**Resultado:** Los pares muestran el número según la tabla, la corrección de `teka`, las palabras sin equivalente, el corrector y los errores que no se adivinan. Varias frases vienen de las señales del docente; por ejemplo, la del día 10 no se aprueba porque su número no coincide con la tabla.

---

### DECISIÓN 25. Prueba con preguntas nuevas y pronombre delante del verbo

**Fecha:** 27 de noviembre de 2026.

**Responsable:** Salo T.

**Problema:** En la sustentación se usarán preguntas que el equipo no conoce. Se probaron 30 preguntas nuevas: 20 salieron bien y 10 fallaron. Uno de los fallos era «¿Ustedes nos escuchan?», que se rechazaba porque el analizador no reconocía «nos» delante del verbo.

**Alternativas consideradas:**

- Rechazar estas frases.
- Agregar a la gramática un pronombre átono opcional antes del verbo, que funciona como objeto.

**Decisión:** Se agregó `<clitico> ::= nos | me | te` antes del verbo en `src/parser_es.erl`. El pronombre pasa a ser el objeto. «los» y «las» no se incluyeron porque se confunden con los artículos.

**Prueba:** `axios:ejecutar(["traducir", "¿Ustedes nos escuchan?"]).`

**Resultado:** «¿Ustedes nos escuchan?» da `ulesh anul rhu ka` / `ʔanem mar shavi ʔenka`. «Ellos no nos vieron» da `iresh anul nukorok`, con la misma forma que la señal del día 4.

---

### DECISIÓN 26. Palabras que el manual no permite traducir

**Fecha:** 27 de noviembre de 2026.

**Responsables:** Maria Paz (vocabulario y explicaciones) y Aleja (verbo «haber»).

**Problema:** Preguntas con «de», «con», «en», «por», «y», «antes» o «hay» se rechazaban diciendo que la palabra «no está en el vocabulario». El motivo real es que el manual no tiene preposiciones, conjunciones ni esos adverbios.

**Alternativas consideradas:**

- Ignorar esas palabras y traducir el resto, lo que cambiaría el sentido (contra la condición 3: no inventar).
- Reconocerlas y explicar exactamente por qué no se traducen.

**Decisión:** Se agregaron a `data/vocabulario_es.txt` con las categorías `preposicion` (rasgo `sin_equivalente`), `conjuncion` y `adverbio`. Antes del análisis, `parser_es` las detecta y devuelve un motivo específico, y «por qué» se reconoce como interrogativo sin equivalente. Los mensajes están en `src/axi_explicar.erl`. Se agregó `hay` como forma de `haber` en `data/reglas_morfologicas.txt` y `data/verbos_es.txt`.

**Prueba:** Pares «¿Ustedes vienen en paz?» y «¿Por qué vinieron?» de `test/pares_traduccion.txt`.

**Resultado:** «¿Ustedes vienen en paz?» explica que el manual no dice cómo se expresa «en»; «Queremos paz y agua» pide separar la pregunta en dos; «¿Por qué vinieron?» explica que no hay interrogativo para «por qué».

---

### DECISIÓN 27. «Cuántos» con el sujeto después del verbo

**Fecha:** 27 de noviembre de 2026.

**Responsable:** Salo T.

**Problema:** «¿Cuántos años tiene su planeta?» daba «demasiados complementos»: el sustantivo de «cuántos» y «su planeta» se tomaban los dos como objeto.

**Alternativas consideradas:**

- Rechazar estas preguntas.
- Si «cuántos» trae su sustantivo, ese sustantivo es el objeto y lo que va después del verbo es el sujeto.

**Decisión:** Se aplicó la segunda regla en `construir_ir` de `src/parser_es.erl`.

**Prueba:** `axios:ejecutar(["traducir", "¿Cuántos años tiene su planeta?"]).`

**Resultado:** La frase se analiza bien (sujeto «su planeta», objeto «años»). No se aprueba porque el manual no tiene el verbo «tener», y el sistema lo explica.

---

### DECISIÓN 28. Interfaz gráfica (bonus)

**Fecha:** 28 de noviembre de 2026.

**Responsable:** Salo C.

**Problema:** El criterio 25 da un bonus por una interfaz gráfica o por la retrotraducción.

**Alternativas consideradas:**

- Retrotraducción de Kethari y Ozh al español.
- Interfaz gráfica con `wx`, la librería gráfica que viene con Erlang.
- Interfaz web.

**Decisión:** Interfaz gráfica con `wx` en `src/axios_gui.erl`. No duplica lógica: llama a las mismas órdenes de la interfaz de comandos (`axios:ejecutar/1`) y muestra lo que imprimen. Tiene campo de pregunta, botón Traducir, casilla de traza, búsqueda de palabra con fecha, y botones para cargar señales, ver el historial, ver las señales y reiniciar la base. Se descartó la interfaz web porque necesitaba un servidor, y la retrotraducción porque requería generar español.

**Prueba:** Abrir la ventana con `erl -noshell -pa ebin -s axios_gui main` y traducir, ver la traza, buscar `teka` y ver el historial.

**Resultado:** La ventana muestra los mismos resultados que la interfaz de comandos.

---

### DECISIÓN 29. README completo

**Fecha:** 29 de noviembre de 2026.

**Responsable:** Gilary.

**Problema:** El README estaba vacío, y la rúbrica evalúa que el proyecto "compila y ejecuta siguiendo el README".

**Alternativas consideradas:**

- Usar archivos de atajo (`axios.bat`, `Emakefile`).
- Usar solo comandos de Erlang, sin archivos extra.

**Decisión:** El README usa solo comandos de Erlang, para no depender de archivos extra. Explica requisitos, compilación, creación de la base, órdenes, interfaz gráfica, pruebas, fases y estructura.

**Prueba:** Seguir el README desde cero en otro computador.

**Resultado:** El proyecto compila, crea la base, traduce, abre la interfaz gráfica y pasa las 109 pruebas siguiendo solo el README.



