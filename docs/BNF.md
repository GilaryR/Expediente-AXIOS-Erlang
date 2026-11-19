# Gramática inicial del español – base para semana 2

Este documento es una base para el parser descendente recursivo. Debe contrastarse
con el BNF definitivo solicitado por el profesor y ampliarse con los casos del
proyecto durante la semana 2.

```text
<pregunta> ::= <pregunta_si_no>
             | <pregunta_interrogativa>
             | <enunciado>

<pregunta_si_no> ::= <sujeto_opcional> <negacion_opcional> <grupo_verbal> <complemento>

<pregunta_interrogativa> ::= <interrogativo> <sujeto_opcional>
                             <negacion_opcional> <grupo_verbal> <complemento>

<enunciado> ::= <sujeto_opcional> <negacion_opcional> <grupo_verbal> <complemento>

<sujeto_opcional> ::= <sujeto> | vacio
<negacion_opcional> ::= no | vacio
<grupo_verbal> ::= <verbo_conjugado>
                 | ir a <infinitivo>
<complemento> ::= <sintagma_nominal> | vacio
<sintagma_nominal> ::= <sustantivo>
                     | <numero> <sustantivo>
                     | <posesivo> <sustantivo>
                     | <adjetivo> <sustantivo>
```

Interrogativos requeridos: qué, cuándo, dónde, cuántos y quién.
El parser debe definir cómo representa plurales, posesivos y preguntas de sí/no.
