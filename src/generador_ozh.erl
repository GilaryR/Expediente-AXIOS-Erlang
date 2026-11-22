%% Declaración del módulo generador de oraciones en lengua Ozh a partir de una Representación Intermedia (IR)
-module(generador_ozh).

%% Exportación de la función principal de generación
-export([generar/1]).

%% -------------------------------------------------------------------
%% Función principal de ensamblaje sintáctico (Orden VSO en Ozh)
%% -------------------------------------------------------------------

%% El expediente no fija la particula epistemica para preguntas nuevas;
%% la decision provisional y su justificacion estan en docs/BITACORA.md.
%% Recibe un mapa IR (Representación Intermedia) con los componentes gramaticales
%% y construye la oración resultante siguiendo la estructura: [Tiempo] + Verbo + Partícula + Sujeto + Objeto + [Interrogativo]
generar(IR) ->
    case {sujeto(IR), complemento(IR), verbo(IR)} of
        {{ok, Sujeto}, {ok, Objeto}, {ok, Verbo}} ->
            %% Obtiene la partícula interrogativa final si existe (ej. cuándo, dónde)
            Inter = palabra_interrogativa(maps:get(interrogativo, IR)),
            %% Determina el marcador temporal preverbal (pasado: "ʔoka", futuro: "venu", presente: vacío)
            PrefijoTiempo = case maps:get(tiempo, maps:get(verbo, IR)) of
                pasado -> ["ʔoka"];
                futuro -> ["venu"];
                _ -> []
            end,
            %% Asigna la partícula epistémica obligatoria tras el verbo ("tho")
            Particula = case maps:get(tipo, IR) of
                pregunta -> "tho";
                _ -> "tho"
            end,
            %% Combina los elementos finales de la cláusula (complemento y palabra interrogativa)
            Final = Objeto ++ Inter,
            %% Une todas las partes separadas por espacios
            {ok, string:join(PrefijoTiempo ++ [Verbo, Particula, Sujeto] ++ Final,
                             " ")};
        %% Propaga cualquier error ocurrido al resolver sujeto, complemento o verbo
        {{error, R}, _, _} -> {error, R};
        {_, {error, R}, _} -> {error, R};
        {_, _, {error, R}} -> {error, R}
    end.

%% -------------------------------------------------------------------
%% Resolución del sujeto (explícito o tácito/inferido)
%% -------------------------------------------------------------------

%% Determina la forma en Ozh del sujeto según si está expresado explícitamente en la oración o debe inferirse
sujeto(IR) ->
    case maps:get(sujeto_explicito, IR) of
        true ->
            case maps:get(sujeto, IR) of
                %% Si el sujeto es un sintagma nominal (mapa con lema, número y posesión)
                #{lema := Lema} = N -> sujeto_nominal(Lema, N);
                %% Si el sujeto es una palabra simple (pronombre o sustantivo directo)
                P ->
                    case axi_lexico:buscar_es(P) of
                        {ok, D} -> {ok, maps:get(ozh, D)};
                        Error -> Error
                    end
            end;
        %% Si el sujeto es tácito, lo infiere a partir de persona y número
        false -> inferir_sujeto(maps:get(sujeto, IR))
    end.

%% Mapea combinaciones de persona y número gramatical a los pronombres personales en Ozh
inferir_sujeto(#{persona := primera, numero := singular}) -> {ok, "ʔen"};
inferir_sujeto(#{persona := segunda, numero := singular}) -> {ok, "sha"};
inferir_sujeto(#{persona := primera, numero := plural}) -> {ok, "ʔenka"};
inferir_sujeto(#{persona := segunda, numero := plural}) -> {ok, "shavi"};
inferir_sujeto(#{persona := tercera, numero := plural}) -> {ok, "oruvi"};
inferir_sujeto(_) -> {ok, "oru"}.

%% Construye un sintagma nominal en Ozh con el orden: [Cuantificador/Número] + Sustantivo + [Posesivo]
sujeto_nominal(Lema, N) ->
    case axi_lexico:buscar_es(Lema) of
        {ok, D} ->
            Base = maps:get(ozh, D),
            case {Base, axi_numeros:generar(ozh, maps:get(numero, N))} of
                %% El guion "-" en el diccionario indica que la palabra no tiene traducción en Ozh
                {"-", _} -> {error, {sin_equivalencia_ozh, Lema}};
                {_, {ok, Numeros}} ->
                    Poss = case maps:get(posesion, N) of
                        undefined -> [];
                        P -> [posesivo_ozh(P)]
                    end,
                    {ok, string:join(Numeros ++ [Base] ++ Poss, " ")};
                {_, Error} -> Error
            end;
        Error -> Error
    end.

%% -------------------------------------------------------------------
%% Resolución del complemento / objeto
%% -------------------------------------------------------------------

%% Traduce y estructura el complemento directo/indirecto en Ozh: [Número] + Sustantivo + [Posesivo]
complemento(IR) ->
    case maps:get(complemento, IR) of
        undefined -> {ok, []};
        #{lema := Lema} = C ->
            case axi_lexico:buscar_es(Lema) of
                {ok, D} ->
                    Base = maps:get(ozh, D),
                    case Base of
                        "-" -> {error, {sin_equivalencia_ozh, Lema}};
                        _ ->
                            case numero(maps:get(numero, C)) of
                                {ok, N} ->
                                    Posesion = case maps:get(posesion, IR) of
                                        undefined -> [];
                                        P -> [posesivo_ozh(P)]
                                    end,
                                    {ok, N ++ [Base] ++ Posesion};
                                Error -> Error
                            end
                    end;
                Error -> Error
            end
    end.

%% -------------------------------------------------------------------
%% Funciones auxiliares de morfología, verbos e interrogativos
%% -------------------------------------------------------------------

%% Convierte determinantes posesivos del español a su forma pronominal pospuesta en Ozh
posesivo_ozh("nuestro") -> "ʔenka";
posesivo_ozh("nuestra") -> "ʔenka";
posesivo_ozh("nuestros") -> "ʔenka";
posesivo_ozh("nuestras") -> "ʔenka";
posesivo_ozh("mi") -> "ʔen";
posesivo_ozh("mis") -> "ʔen";
posesivo_ozh("tu") -> "sha";
posesivo_ozh("tus") -> "sha";
posesivo_ozh("su") -> "oru";
posesivo_ozh("sus") -> "oru".

%% Genera la representación numérica en Ozh mediante axi_numeros si existe un valor numérico
numero(undefined) -> {ok, []};
numero(N) -> axi_numeros:generar(ozh, N).

%% Traduce la raíz verbal al Ozh y aplica prefijo interrogativo ("ʔa") y partícula de negación ("ne") si corresponden
verbo(IR) ->
    Raiz = maps:get(raiz, maps:get(verbo, IR)),
    case axi_lexico:buscar_es(Raiz) of
        {ok, D} ->
            Base = maps:get(ozh, D),
            Q = maps:get(tipo, IR) =:= pregunta,
            %% En oraciones interrogativas se antepone el prefijo "ʔa" al verbo
            Verb = case Q of true -> "ʔa" ++ Base; false -> Base end,
            %% En oraciones negativas se antepone la partícula "ne"
            Neg = case maps:get(negacion, IR) of true -> ["ne"]; false -> [] end,
            {ok, string:join(Neg ++ [Verb], " ")};
        Error -> Error
    end.

%% Busca la traducción en Ozh de la palabra interrogativa (si la oración contiene una)
palabra_interrogativa(undefined) -> [];
palabra_interrogativa(P) ->
    case axi_lexico:buscar_es(P) of
        {ok, D} -> [maps:get(ozh, D)];
        _ -> []
    end.