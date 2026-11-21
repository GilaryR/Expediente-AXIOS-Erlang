# Gramática española para el traductor Axios

El parser descendente recursivo implementa una gramática de frases cortas. Primero normaliza y tokeniza; después reconoce el interrogativo, la negación, el verbo y sus rasgos morfológicos, el sujeto explícito u omitido y un complemento nominal. Un término que no figura en los datos produce un rechazo explicativo y no se traduce por aproximación.

```text
<entrada> ::= <pregunta> | <enunciado>
<pregunta> ::= <pregunta_si_no> | <pregunta_interrogativa>
<pregunta_si_no> ::= <sujeto_opcional> <negacion_opcional> <predicado> 
<pregunta_interrogativa> ::= <interrogativo> <sujeto_opcional>
                             <negacion_opcional> <predicado>
<enunciado> ::= <sujeto_opcional> <negacion_opcional> <predicado>
<interrogativo> ::= que | cuando | donde | cuantos | quien | a quien
<sujeto_opcional> ::= <pronombre> | <sintagma_nominal> | vacio
<negacion_opcional> ::= no | vacio
<predicado> ::= <verbo_conjugado> <complemento>
              | <forma_ir> a <infinitivo> <complemento>
<complemento> ::= <sintagma_nominal> | vacio
<sintagma_nominal> ::= <numero_opcional> <posesivo_opcional>
                       <sustantivo> <plural_opcional>
<plural_opcional> ::= s | es | vacio
```

Los interrogativos aparecen al inicio en español. `a quién` se representa como interrogativo de objeto; el interrogativo simple `quién` es de sujeto si no hay sujeto explícito. El sujeto omitido se infiere de persona y número del verbo. Los sintagmas nominales se aceptan como sujeto en construcciones copulativas e intransitivas. Los artículos se descartan porque las lenguas del manual no los tienen. La cantidad se conserva como entero y el plural como rasgo independiente.

## Representación intermedia

`parser_es:analizar/1` devuelve un mapa con tipo de frase, interrogativo y su rol, sujeto, negación, lema y rasgos del verbo, complemento, número, plural y posesión. Los generadores consumen este mapa, no tokens en español.

El parser de esta etapa se limita a la gramática anterior y a las formas verbales contenidas en `data/reglas_morfologicas.txt`. No intenta interpretar coordinaciones ni frases subordinadas.
