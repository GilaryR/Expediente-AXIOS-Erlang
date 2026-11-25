%% ============================================================
%% axi_lexico: aquí se hacen todas las consultas al léxico y a las
%% reglas. Todo sale de la base de datos: ningún otro módulo lee
%% los archivos de data/.
%%
%% Cada palabra tiene una vigencia, con "desde" y "hasta":
%%   - hasta = vigente  -> la palabra todavía significa eso
%%   - hasta = una fecha -> ese significado dejó de valer ese día
%% Cuando llega una corrección no borramos nada: cerramos la entrada
%% vieja y creamos una nueva. Así podemos saber qué significaba una
%% palabra en cualquier fecha (lo pide el enunciado).
%% ============================================================
-module(axi_lexico).

-export([traducir/2, buscar/2, buscar/3, vigentes/1,
         existe_concepto/1, historia/1, en_fecha/2, completar_fecha/1,
         aplicar_correccion/5, agregar_entrada/5,
         regla/2, lista_regla/2,
         vocab/1, vocabulario/0, verbos/0, intransitivo/1,
         sujeto_omitido/2, numeros_alien/0]).

%% ------------------------------------------------------------
%% Léxico alienígena
%% ------------------------------------------------------------

%% Todas las palabras que todavía valen en una lengua (kethari u ozh).
vigentes(Lengua) ->
    [E || E = #{lengua := L, hasta := vigente} <- axi_db:todos(lexico),
          L =:= Lengua].

%% Busca la palabra alienígena para algo en español.
%%   traducir(kethari, "nave") -> {ok, la entrada de kum}
%%   traducir(ozh, "nave")     -> {ok, la entrada de gor}
%% Si hay varias opciones, como "nosotros" (anul y anir), se usa la
%% primera que se guardó.
%% Si no hay ninguna, devuelve error y explica por qué.
traducir(Lengua, Concepto) ->
    case [E || E = #{significado := S} <- vigentes(Lengua), S =:= Concepto] of
        [Entrada | _] -> {ok, Entrada};
        [] -> {error, {sin_equivalencia, Lengua, Concepto, motivo(Lengua, Concepto)}}
    end.

%% Dice por qué no encontramos la palabra. Hay dos casos:
%%   1. Nunca existió (no está en el manual ni en las señales).
%%   2. Existió pero una corrección le cambió el significado.
%%      En ese caso decimos cuál era la palabra, cuándo se corrigió
%%      y qué significa ahora.
motivo(Lengua, Concepto) ->
    %% Entradas de ese concepto que ya no están vigentes
    Cerradas = [E || E = #{lengua := L, significado := S, hasta := H}
                         <- axi_db:todos(lexico),
                     L =:= Lengua, S =:= Concepto, H =/= vigente],
    case Cerradas of
        [] -> no_esta_en_el_manual_ni_en_las_senales;
        [#{palabra := P, hasta := H} | _] ->
            %% Buscamos qué significa ahora esa misma palabra
            Nuevo = [S || #{lengua := L, palabra := P2, significado := S,
                            hasta := vigente} <- axi_db:todos(lexico),
                          L =:= Lengua, P2 =:= P],
            {palabra_corregida, P, H, Nuevo}
    end.

%% Lo contrario de traducir: dada una palabra alienígena, qué significa.
%%   buscar(kethari, "kum") -> las entradas vigentes de kum ("nave")
%% Devuelve una lista porque una palabra podría tener varias entradas.
buscar(Lengua, Palabra) ->
    [E || E = #{palabra := P} <- vigentes(Lengua), P =:= Palabra].

%% Igual que buscar/2, pero solo deja las de una categoría
%% (por ejemplo, solo los verbos).
buscar(Lengua, Palabra, Categoria) ->
    [E || E = #{categoria := C} <- buscar(Lengua, Palabra), C =:= Categoria].

%% ¿Este concepto tiene palabra vigente en alguna de las dos lenguas?
%% Sirve para no inventar nada: si da false, no hay cómo traducirlo.
existe_concepto(Concepto) ->
    lists:any(fun(#{significado := S, hasta := H}) ->
                      S =:= Concepto andalso H =:= vigente
              end, axi_db:todos(lexico)).

%% Todo lo que ha pasado con un término, vigente o no.
%% Sirve tanto con la palabra alienígena ("teka") como con el
%% significado en español ("tierra").
historia(Termino) ->
    [E || E = #{palabra := P, significado := S} <- axi_db:todos(lexico),
          P =:= Termino orelse S =:= Termino].

%% Qué significaba un término en una fecha.
%% Una entrada servía en esa fecha si:
%%   - empezó antes o ese mismo momento (desde =< Fecha), y
%%   - sigue vigente o se cerró después (hasta > Fecha).
%% Las fechas se comparan como texto, que funciona por el formato
%% "AAAA-MM-DD HH:MM:SS" de axi_db:ahora().
en_fecha(Termino, Fecha0) ->
    Fecha = completar_fecha(Fecha0),
    [E || E = #{desde := D, hasta := H} <- historia(Termino),
          D =< Fecha, H =:= vigente orelse H > Fecha].

%% Completa la fecha si el usuario la escribe incompleta:
%%   "2026-11-24"       -> "2026-11-24 23:59:59" (todo ese día)
%%   "2026-11-24 10:30" -> "2026-11-24 10:30:00"
%% Si ya viene completa, se deja igual.
completar_fecha(F) when length(F) =:= 10 -> F ++ " 23:59:59";
completar_fecha(F) when length(F) =:= 16 -> F ++ ":00";
completar_fecha(F) -> F.

%% ------------------------------------------------------------
%% Correcciones del manual
%% Una línea de corrección se ve así:
%%   CORRECCION|kethari|teka|tierra|territorio reclamado
%% O sea: en kethari, "teka" ya no es "tierra", es "territorio reclamado".
%% ------------------------------------------------------------
aplicar_correccion(Lengua, Palabra, Anterior, Nuevo, Fuente) ->
    Ahora = axi_db:ahora(),
    %% Entradas con el significado viejo (las que hay que cerrar)
    Viejas = [E || E = #{palabra := P, significado := S}
                       <- vigentes(Lengua), P =:= Palabra, S =:= Anterior],
    %% ¿Ya existe la entrada con el significado nuevo?
    YaExiste = [E || E = #{palabra := P, significado := S}
                         <- vigentes(Lengua), P =:= Palabra, S =:= Nuevo],
    case {Viejas, YaExiste} of
        %% No hay nada viejo y lo nuevo ya está: esta corrección ya se
        %% había aplicado antes (por ejemplo, cargaron el archivo dos veces).
        {[], [_ | _]} ->
            {ok, ya_aplicada};
        _ ->
            %% Paso 1: cerramos el significado viejo con la fecha de hoy
            lists:foreach(fun(E) ->
                                  axi_db:reemplazar(lexico, E, E#{hasta => Ahora})
                          end, Viejas),
            %% Paso 2: creamos la entrada nueva con la misma categoría.
            %% Si no encontramos la vieja, suponemos que es sustantivo.
            Categoria = case Viejas of
                [#{categoria := C} | _] -> C;
                [] -> "sustantivo"
            end,
            ok = agregar_entrada(Lengua, Palabra, Nuevo, Categoria, Fuente, Ahora),
            %% Avisamos si sí encontramos el significado viejo o no
            Aviso = case Viejas of
                [] -> anterior_no_encontrado;
                _ -> anterior_cerrado
            end,
            {ok, Aviso}
    end.

%% Agrega una palabra nueva con la fecha de ahora.
%% Se usa, por ejemplo, cuando una señal trae una palabra que no estaba.
agregar_entrada(Lengua, Palabra, Significado, Categoria, Fuente) ->
    agregar_entrada(Lengua, Palabra, Significado, Categoria, Fuente, axi_db:ahora()).

%% Igual, pero con una fecha que le pasamos (la usa aplicar_correccion
%% para que el cierre y la entrada nueva tengan la misma fecha).
agregar_entrada(Lengua, Palabra, Significado, Categoria, Fuente, Ahora) ->
    axi_db:insertar(lexico, #{id => axi_db:nuevo_id(), lengua => Lengua,
                              palabra => Palabra, significado => Significado,
                              categoria => Categoria, fuente => Fuente,
                              desde => Ahora, hasta => vigente}).

%% ------------------------------------------------------------
%% Reglas gramaticales (sufijos, partículas, prefijos...)
%% ------------------------------------------------------------

%% Devuelve el valor de una regla de una lengua.
%%   regla(kethari, pregunta) -> "ka"
%% Si la regla no está en la base, el programa para con error,
%% porque no podemos traducir sin ella (y no vamos a inventarla).
regla(Lengua, Regla) ->
    case [V || #{lengua := L, regla := R, valor := V} <- axi_db:todos(regla_alien),
               L =:= Lengua, R =:= Regla] of
        [V | _] -> V;
        [] -> erlang:error({regla_no_definida, Lengua, Regla})
    end.

%% Para reglas que tienen varios valores separados por coma.
%% Por ejemplo, las partículas de Ozh que van después del verbo:
%%   "zi,mar,tho" -> ["zi", "mar", "tho"]
lista_regla(Lengua, Regla) ->
    string:split(regla(Lengua, Regla), ",", all).

%% Todas las cifras de Kethari y Ozh (0 a 9).
numeros_alien() ->
    axi_db:todos(numero_alien).

%% ------------------------------------------------------------
%% Español
%% ------------------------------------------------------------

%% Todas las entradas de una palabra en español.
%% Puede salir más de una si la palabra tiene varias categorías.
vocab(Palabra) ->
    [V || V = #{palabra := P} <- axi_db:todos(vocab_es), P =:= Palabra].

%% Lista de todas las palabras en español, sin repetir.
%% La usa el corrector para comparar con Levenshtein.
vocabulario() ->
    lists:usort([P || #{palabra := P} <- axi_db:todos(vocab_es)]).

%% Lista de todos los verbos en infinitivo ("enviar", "llegar"...).
verbos() ->
    [I || #{infinitivo := I} <- axi_db:todos(verbo_es)].

%% ¿El verbo es intransitivo? (no lleva objeto, como "llegar")
intransitivo(Infinitivo) ->
    lists:any(fun(#{infinitivo := I, tipo := T}) ->
                      I =:= Infinitivo andalso T =:= "intransitivo"
              end, axi_db:todos(verbo_es)).

%% Qué pronombre poner cuando la pregunta no trae sujeto.
%% Kethari y Ozh siempre necesitan sujeto, así que en
%% "¿Cuándo llegan?" hay que deducirlo con la persona y el número
%% del verbo. Si no hay regla para ese caso, devuelve error.
sujeto_omitido(Persona, Numero) ->
    case [P || #{persona := Pe, numero := N, pronombre := P} <- axi_db:todos(regla_es),
               Pe =:= Persona, N =:= Numero] of
        [P | _] -> {ok, P};
        [] -> {error, {sujeto_no_deducible, Persona, Numero}}
    end.