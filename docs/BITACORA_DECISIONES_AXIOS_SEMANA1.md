# BITÁCORA DE DECISIONES

## Proyecto: Expediente AXIOS

**Lenguaje:** Erlang  
**Semana:** 1 de 3  
**Integrantes:** Gilary Rugeles, Salome Carmona, Alejandra Ortega, Salome Toro, Maria Paz Puerta 

---

### DECISIÓN 1. Organización inicial del proyecto

**Fecha:** 16 de noviembre de 2026.

**Responsable:** Gilary, con participación del equipo.

**Problema:** Era necesario establecer una estructura organizada para que los cinco integrantes pudieran desarrollar sus respectivos módulos sin mezclar archivos ni dificultar la integración.

**Alternativas consideradas:**

- Trabajar inicialmente con todos los archivos en una misma carpeta.
- Crear una estructura organizada por carpetas y responsabilidades.
- Permitir que cada integrante organizara los archivos de manera independiente.

**Decisión:** Crear una estructura común para el proyecto, separando el código fuente en `src`, las pruebas en `test`, los archivos externos en `data` y la documentación en `docs`.

**Prueba:** Verificar que los archivos de cada integrante estuvieran ubicados en las carpetas correspondientes y que el proyecto pudiera compilarse utilizando esa estructura.

**Resultado:** Se estableció una estructura común para el repositorio, facilitando la organización y posterior integración de los componentes.

---

### DECISIÓN 2. Implementación del normalizador

**Fecha:** 16 al 20 de noviembre de 2026.

**Responsable:** Gilary

**Problema:** Los textos recibidos pueden contener mayúsculas, espacios innecesarios, tildes y números escritos con palabras, lo que puede dificultar su procesamiento.

**Alternativas consideradas:**

- Procesar directamente el texto original.
- Normalizar el texto antes de enviarlo a los siguientes módulos.
- Realizar las transformaciones directamente dentro de cada módulo.

**Decisión:** Centralizar las operaciones de normalización en `src/normalizador.erl` y mantener los datos necesarios para la conversión de números en `data/numeros_es.txt`.

**Prueba:** Ejecutar diferentes entradas desde la consola de Erlang para comprobar la conversión a minúsculas, la eliminación de espacios innecesarios, la normalización de tildes y la conversión de números.

**Resultado:** Las pruebas manuales mostraron resultados correctos. Por ejemplo, `"  HOLA   MUNDO  "` se transformó en `"hola mundo"` y `"tengo cinco libros"` se convirtió en `"tengo 5 libros"`.

---

### DECISIÓN 3. Construcción del analizador léxico

**Fecha:** 16 al 20 de noviembre de 2026.

**Responsable:** Gilary.

**Problema:** Se necesitaba dividir los textos en elementos reconocibles para facilitar su procesamiento posterior.

**Alternativas consideradas:**

- Utilizar herramientas externas para generar el analizador.
- Construir el reconocimiento léxico mediante lógica propia en Erlang.

**Decisión:** Implementar el analizador léxico en `src/lexer_es.erl`, mediante un recorrido manual de los caracteres, sin utilizar generadores externos como `leex`, `yecc` o ANTLR.

**Prueba:** Analizar frases como `"Hola mundo"`, `"Yo quiero comer"` y `"El niño juega en casa"`, comprobando los tokens obtenidos y sus posiciones.

**Resultado:** El analizador reconoció correctamente las palabras de las frases probadas y devolvió sus posiciones dentro del texto.

---

### DECISIÓN 4. Corrección ortográfica mediante vocabulario externo

**Fecha:** 16 al 20 de noviembre de 2026.

**Responsable:** Maria Paz.

**Problema:** El sistema necesita identificar palabras conocidas y detectar posibles errores ortográficos sin modificar automáticamente cualquier palabra desconocida.

**Alternativas consideradas:**

- Utilizar un diccionario externo o una librería de corrección.
- Implementar un mecanismo propio de comparación de palabras.
- Guardar las palabras directamente dentro del código fuente.

**Decisión:** Desarrollar el corrector en `src/corrector.erl`, utilizando el vocabulario español almacenado en `data/vocabulario_es.txt` y un mecanismo de comparación mediante distancia de Levenshtein.

**Prueba:** Cargar el vocabulario y probar palabras correctas, desconocidas y escritas incorrectamente, como `komer`, `hola`, `casa` y `holaa`.

**Resultado:** Se comprobó que el corrector puede sugerir correcciones. Por ejemplo, `komer` fue corregida a `comer`. También se identificó que palabras comunes como `hola` y `casa` aparecen como desconocidas, por lo que será necesario ampliar el vocabulario en las siguientes semanas.

---

### DECISIÓN 5. Implementación del análisis morfológico

**Fecha:** 16 al 20 de noviembre de 2026.

**Responsable:** Aleja.

**Problema:** El sistema necesita reconocer diferentes formas de los verbos y obtener información sobre su raíz, tiempo, persona y número.

**Alternativas consideradas:**

- Utilizar una librería externa de procesamiento lingüístico.
- Implementar reglas propias de reconocimiento morfológico.
- Almacenar las reglas y los verbos directamente dentro del módulo.

**Decisión:** Desarrollar el análisis morfológico en `src/morfologia.erl` y mantener las reglas y los verbos en archivos externos: `data/reglas_morfologicas.txt` y `data/verbos_es.txt`.

**Prueba:** Ejecutar análisis de diferentes formas verbales, incluyendo `comiendo`, `comí`, `vimos`, `comer` y `hablar`.

**Resultado:** Se reconocieron correctamente las formas `comiendo`, `comí` y `vimos`. Sin embargo, los infinitivos `comer` y `hablar` devolvieron `verbo_no_reconocido`. Se identificó la necesidad de revisar las reglas y los datos disponibles.

---

### DECISIÓN 6. Procesamiento de las señales de la semana 1

**Fecha:** 17 al 20 de noviembre de 2026.

**Responsables:** Salo T y Gilary.

**Problema:** El proyecto necesitaba incorporar las señales suministradas para la primera semana y procesarlas mediante los módulos desarrollados.

**Alternativas consideradas:**

- Escribir las señales directamente dentro del código.
- Almacenar las señales en un archivo externo y procesarlas desde el módulo correspondiente.

**Decisión:** Utilizar `data/senales_semana1.txt` como archivo de entrada y `src/procesador_senales.erl` como componente encargado de su procesamiento.

**Prueba:** Verificar la cantidad de registros del archivo y ejecutar las pruebas de procesamiento para comprobar la lectura y conservación de sus datos.

**Resultado:** Se incorporaron 15 señales correspondientes a los siete días. Las pruebas automáticas comprobaron el procesamiento de las 15 señales, la conservación de datos y la integración con otros componentes.

---

### DECISIÓN 7. Implementación de pruebas automáticas con EUnit

**Fecha:** 18 al 20 de noviembre de 2026.

**Responsables:** Salo C.

**Problema:** Era necesario comprobar que los módulos funcionaran correctamente y detectar errores antes de continuar con el desarrollo.

**Alternativas consideradas:**

- Realizar únicamente pruebas manuales desde la consola.
- Crear pruebas automáticas utilizando EUnit.
- Combinar pruebas automáticas y manuales.

**Decisión:** Utilizar EUnit para validar los módulos y complementar estas pruebas con ejecuciones manuales desde la consola de Erlang.

**Prueba:** Compilar los archivos de prueba y ejecutar las siete suites correspondientes a normalización, análisis léxico, corrección, morfología y procesamiento de señales.

**Resultado:** Se ejecutaron 48 pruebas automáticas, todas aprobadas y ninguna fallida. Adicionalmente, se realizaron pruebas manuales que permitieron identificar aspectos pendientes en el vocabulario y el reconocimiento morfológico.