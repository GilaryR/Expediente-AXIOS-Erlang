# Gramáticas del traductor Axios

Este documento describe las tres gramáticas que usa el sistema:

1. La del **español**, que analiza `src/parser_es.erl` (descendente recursivo).
2. La de **Kethari** y la de **Ozh**, que analiza `src/validador_alien.erl` antes de aprobar una traducción.

Cada no terminal corresponde a una función con el mismo nombre en el código. Las palabras concretas (pronombres, sustantivos, sufijos, partículas) **no** están en el código: se consultan en la base de datos (`axi_lexico`). Solo las palabras gramaticales del español que forman la estructura (`a`, `no`, `ir`) aparecen como terminales de la BNF.

---

## 1. Español (`parser_es.erl`)

Antes del análisis sintáctico el texto pasa por el normalizador (minúsculas, sin tildes, sin signos, números en cifras), el AFD léxico y el corrector. La gramática recibe palabras ya corregidas.

```text
<oracion>          ::= [<interrogativo> [<sn_interrogado>]] [<sujeto>] [<negacion>]
                       <grupo_verbal> <postverbales>

<interrogativo>    ::= [a] <palabra_interrogativa>
<palabra_interrogativa> ::= que | cuando | donde | cuantos | cuantas | quien | quienes
<sn_interrogado>   ::= <sintagma_nominal>          (solo después de "cuantos")

<sujeto>           ::= <sintagma_nominal> | <pronombre>
<pronombre>        ::= yo | tu | usted | el | ella | nosotros | nosotras
                     | ustedes | ellos | ellas
<negacion>         ::= no

<grupo_verbal>     ::= <forma_de_ir> a <infinitivo>        (futuro con "ir a")
                     | <verbo_conjugado>

<postverbales>     ::= ε | <complemento> | <complemento> <complemento>
<complemento>      ::= a <sujeto> | <sujeto>

<sintagma_nominal> ::= [<articulo>] [<posesivo>] [<cantidad>] <sustantivo> [<adjetivo>]
<articulo>         ::= el | la | los | las | un | una | unos | unas
<posesivo>         ::= mi | mis | tu | tus | su | sus | nuestro | nuestra | nuestros | nuestras
<cantidad>         ::= <numero>          (0 a 9999; el normalizador ya convirtió las letras)
<sustantivo>       ::= palabra con categoría "sustantivo" en el vocabulario (lema y número)
<adjetivo>         ::= palabra con categoría "adjetivo" (por ahora solo "reclamado")
<verbo_conjugado>  ::= forma que reconoce el analizador morfológico
<infinitivo>       ::= infinitivo de la lista de verbos
```

### Reglas para decidir los papeles (sujeto / objeto)

La BNF reconoce los constituyentes; estas reglas deciden qué papel cumple cada uno:

| Caso | Papel | Ejemplo |
|---|---|---|
| Complemento con `a` delante | objeto | «no vimos **a ustedes**» |
| Pronombre después del verbo y no hay sujeto | sujeto | «¿es **él** una criatura?» |
| Sustantivo después de un verbo **intransitivo** y no hay sujeto | sujeto | «¿dónde está **tu planeta**?», «llegan **quince naves**» |
| Cualquier otro complemento | objeto | «vimos **dos estrellas**» |
| `quien` sin `a` y sin otro sujeto | sujeto | «¿**quién** envió el mensaje?» |
| `a quien` | objeto | «¿**a quién** escuchan ustedes?» |
| `cuantos` + sustantivo | pregunta la cantidad de ese sustantivo | «¿**cuántos ciclos** esperan?» |
| `cuando`, `donde` | adverbio | «¿**cuándo** llegan?» |
| No hay sujeto | se deduce del verbo (tabla `regla_es`) | «¿cuándo llegan?» → ustedes |

El verbo es transitivo o intransitivo según `data/verbos_es.txt`.

**Pregunta o enunciado.** Es pregunta si el texto original trae `¿` o `?`, si hay palabra interrogativa, o si el pronombre sujeto va después del verbo («quieren ustedes paz»).

**Formas ambiguas.** Sin tildes, «llego» puede ser *yo llego* o *él llegó*. El analizador morfológico devuelve las dos lecturas y el sintáctico elige la que concuerda con el sujeto.

---

## 2. Representación intermedia (IR)

`parser_es:analizar/1` devuelve un mapa que no contiene ninguna palabra de Kethari ni de Ozh. Los conceptos se nombran con el lema español, que es la clave del léxico.

```erlang
#{tipo          => pregunta | enunciado,
  interrogativo => ninguno | #{concepto => "cuando", rol => adverbio | sujeto | objeto | cantidad},
  negacion      => true | false,
  verbo         => #{concepto => "venir", tiempo => presente | pasado | futuro,
                     persona => primera | segunda | tercera, numero => singular | plural,
                     forma => "vendran"},
  sujeto        => Participante,
  objeto        => ninguno | Participante}

Participante ::= #{clase => pronombre, concepto => "ustedes", explicito => true | false}
               | #{clase => nominal, concepto => "nave", plural => true | false,
                   cantidad => ninguno | 15 | interrogativa, poseedor => ninguno | "nosotros"}
               | #{clase => interrogativo, concepto => "quien"}
```

Ejemplo: «¿Cuándo vendrán ustedes?»

```erlang
#{tipo => pregunta,
  interrogativo => #{concepto => "cuando", rol => adverbio},
  negacion => false,
  verbo => #{concepto => "venir", tiempo => futuro, persona => tercera, numero => plural, ...},
  sujeto => #{clase => pronombre, concepto => "ustedes", explicito => true},
  objeto => ninguno}
```

---

## 3. Kethari (`validador_alien.erl`)

```text
<k_oracion>    ::= [<k_interrogativo>] { <k_sintagma> } <k_verbo> [ka]
<k_sintagma>   ::= <k_pronombre>
                 | [<k_pronombre>] [<k_numero>] <k_sustantivo>      (poseedor delante)
<k_verbo>      ::= [nu] <raiz_verbal> [ok | ime]
<k_sustantivo> ::= <raiz_nominal> [esh]
<k_numero>     ::= <cifra> { - <cifra> }
```

Restricciones que se comprueban:

- Si hay palabra interrogativa, va al principio y la frase termina en `ka`.
- Debe haber sujeto (al menos un sintagma), salvo que el interrogativo sea `sem` (quién).
- El verbo va al final (antes de `ka`).
- Un número va delante de un sustantivo; si vale más de 1, el sustantivo lleva `esh`.

## 4. Ozh (`validador_alien.erl`)

```text
<o_oracion>    ::= [ʔoka | venu] [ne] <o_verbo> <particula> { <o_sintagma> } [<o_interrogativo>]
<o_verbo>      ::= [ʔa] <raiz_verbal>
<particula>    ::= zi | mar | tho
<o_sintagma>   ::= <o_pronombre>
                 | [<o_numero>] <o_sustantivo> [<o_pronombre>]           (poseedor detrás)
<o_numero>     ::= <cifra> { - <cifra> }
```

Restricciones que se comprueban:

- La partícula va justo después del verbo.
- Si hay palabra interrogativa, va al final y el verbo lleva `ʔa-`.
- Debe haber sujeto, salvo que el interrogativo sea `wis` (quién).
- Los sustantivos no tienen plural (una forma como `goresh` no se reconoce).

Las marcas (`ka`, `nu`, `ok`, `ime`, `esh`, `ʔoka`, `venu`, `ne`, `ʔa`, `zi`, `mar`, `tho`) se leen de la tabla `regla_alien` de la base de datos.

Además de la gramática, el traductor compara lo que leyó el validador (pregunta, negación, tiempo) con la IR: si no coinciden, la traducción no se aprueba.
