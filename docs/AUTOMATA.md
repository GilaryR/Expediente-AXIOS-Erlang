# Autómata léxico de español

## Descripción

El archivo `lexer_es.erl` implementa manualmente un analizador léxico mediante un recorrido carácter por carácter. No utiliza generadores de analizadores como `leex`, `yecc` ni herramientas externas.

El objetivo es reconocer los elementos que componen un texto en español y clasificarlos en tokens.

## Estados conceptuales

- **Inicio:** examina el siguiente carácter y determina qué tipo de elemento comienza.
- **Espacio:** reconoce espacios, tabulaciones y saltos de línea. Los consume sin generar tokens.
- **Palabra:** reconoce letras consecutivas, incluyendo vocales acentuadas, la ü y la ñ.
- **Número:** reconoce dígitos consecutivos y los agrupa en un solo token.
- **Signo:** reconoce signos de puntuación, interrogación y exclamación.
- **Desconocido:** identifica caracteres que no pertenecen a los grupos anteriores.

Estos estados se representan mediante las condiciones y llamadas recursivas de las funciones del lexer; no se utiliza una variable explícita para almacenar el estado.

## Estructura de los tokens

Cada token contiene tres elementos:

1. Tipo: clasificación del elemento.
2. Lexema: contenido reconocido.
3. Posición: ubicación inicial dentro del texto.

Las posiciones comienzan en 1 y cuentan puntos de código Unicode.

## Ejemplo

Entrada:

`cuando llegan 15 naves?`

Resultado:

```erlang
{ok, [
    {palabra,"cuando",1},
    {palabra,"llegan",8},
    {numero,"15",15},
    {palabra,"naves",18},
    {signo,"?",23}
]}
```

## Funcionamiento

El analizador comienza en la primera posición del texto. Examina cada carácter y determina a qué grupo pertenece.

Cuando encuentra una palabra o un número, utiliza la función `tomar_mientras/3` para reunir los caracteres consecutivos que pertenecen al mismo grupo.

Cuando encuentra un espacio, avanza sin crear un token. Cuando encuentra un signo o un carácter desconocido, genera el token correspondiente y continúa el recorrido.

El proceso termina cuando ya no quedan caracteres por analizar y devuelve la lista de tokens en el orden original.