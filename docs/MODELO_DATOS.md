# Modelo de datos (base local DETS)

La base vive en un solo archivo, `data/axios.dets` (tabla DETS de tipo `bag`). No se sube a Git: se crea con `axios iniciar`, que ejecuta `src/axi_semillas.erl` (el script que crea la base) a partir de los archivos de `data/`.

Cada registro es `{Tipo, Datos}`: el primer elemento dice qué es y el segundo es un mapa. Se eligió DETS porque es el almacenamiento propio de Erlang permitido en la sección 5.1 y no necesita instalar nada.

```mermaid
erDiagram
    LEXICO {
        int id
        atom lengua "kethari | ozh"
        string palabra "teka"
        string significado "tierra"
        string categoria "sustantivo"
        string fuente "manual-0.7 | correccion:archivo"
        string desde "2026-11-24 10:00:00"
        string hasta "vigente | fecha"
    }
    CORRECCION {
        int id
        atom lengua
        string palabra
        string anterior
        string nuevo
        string archivo
        string fecha
    }
    SENAL {
        int id
        int dia
        string voz
        string transcripcion
        string salida
        term verificacion "consistente | inconsistente"
        string archivo
        string fecha
    }
    PREGUNTA {
        int id
        string fecha
        string texto_original
        string texto_normalizado
        list correcciones
        map ir
        map kethari "texto, estado, significados usados"
        map ozh
        atom estado "aprobada | no_aprobada | rechazada"
        string explicacion
    }
    VOCAB_ES {
        string palabra
        string categoria
        list rasgos
    }
    VERBO_ES {
        string infinitivo
        string tipo "transitivo | intransitivo"
    }
    MORFO {
        tuple regla
    }
    NUMERO_ES {
        string palabra
        term valor
    }
    NUMERO_ALIEN {
        int valor
        string kethari
        string ozh
    }
    REGLA_ALIEN {
        atom lengua
        atom regla
        string valor
    }
    REGLA_ES {
        atom persona
        atom numero
        string pronombre
    }

    CORRECCION ||--|{ LEXICO : "cierra una entrada y crea otra"
    PREGUNTA }o--|{ LEXICO : "guarda los significados usados"
    SENAL }o--o{ LEXICO : "se verifica con"
    VOCAB_ES ||--o{ LEXICO : "lema = significado"
    VERBO_ES ||--o{ LEXICO : "infinitivo = significado"
    MORFO }o--|| VERBO_ES : "reconoce formas de"
    REGLA_ES }o--|| VOCAB_ES : "pronombre = palabra"
    NUMERO_ES }o--o{ PREGUNTA : "convierte números al normalizar"
    NUMERO_ALIEN }o--o{ SENAL : "verifica los números de"
    REGLA_ALIEN }o--o{ LEXICO : "marcas que acompañan a"
```
Las tablas de catálogo (`vocab_es`, `verbo_es`, `morfo`, `numero_es`, `numero_alien`, `regla_alien`, `regla_es`) se llenan una sola vez desde el manual y luego solo se leen. Como DETS no tiene llaves foráneas, no se enlazan por un identificador sino por valor: el lema español (por ejemplo «nave» o «venir») es la clave común con el campo `significado` del léxico.

## Versiones del léxico

Cada entrada de `lexico` tiene `desde` y `hasta`. Cuando llega `CORRECCION|kethari|teka|tierra|territorio reclamado`:

1. La entrada `teka = tierra` se cierra: `hasta` = fecha de la carga.
2. Se crea `teka = territorio reclamado` con `desde` = esa fecha y `hasta = vigente`.
3. Se guarda el registro `correccion`.

Así `axios palabra teka en <fecha>` responde «tierra» si la fecha es anterior a la carga de la corrección y «territorio reclamado» si es posterior, y `axios palabra teka` muestra las dos versiones. Además, cada `pregunta` guarda los significados que se usaron al traducirla, de modo que el historial muestra qué se creía en ese momento.

## Qué tabla usa cada módulo

| Módulo | Lee | Escribe |
|---|---|---|
| `axi_semillas` | archivos de `data/` | todo lo del manual |
| `normalizador` | `numero_es` | — |
| `corrector` | `vocab_es`, `morfo` | — |
| `morfologia` | `morfo`, `verbo_es` | — |
| `parser_es` | `vocab_es`, `verbo_es`, `regla_es`, `lexico` | — |
| `generador_kethari`, `generador_ozh` | `lexico`, `regla_alien`, `numero_alien` | — |
| `validador_alien` | `lexico`, `regla_alien`, `numero_alien` | — |
| `procesador_senales` | — | `senal`, `correccion`, `lexico` |
| `traductor` | — | `pregunta` |
