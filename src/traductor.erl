%% ============================================================
%% traductor: orquestador del flujo completo de traducción.
%%
%% Fases del procesamiento:
%%  1. Normalizador          normalizador:normalizar/1
%%  2. Analizador léxico     lexer_es:analizar/1 (AFD)
%%  3. Corrector             corrector:corregir/1 (Levenshtein)
%%  4. Morfología del verbo  morfologia (la usa el analizador sintáctico)
%%  5. Analizador sintáctico parser_es:analizar_palabras/2
%%  6. Representación intermedia (la devuelve el analizador)
%%  7. Generadores           generador_kethari, generador_ozh
%%  8. Validador             validador_alien
%%
%% Condiciones de Axios:
%%  - Ninguna pregunta se pierde: todo se registra en la base, aunque falle.
%%  - No sale nada que el validador no reconozca.
%%  - No se inventa: si falta una palabra, se explica por qué.
%% ============================================================
-module(traductor).
-export([traducir/1, traducir/2]).

traducir(Texto) -> traducir(Texto, #{}).

%% Ejecuta las 8 fases sobre Texto y guarda el resultado en axi_db.
%% Opciones: #{traza => true} imprime la salida de cada fase.
traducir(Texto, Opciones) ->
    Traza = maps:get(traza, Opciones, false),
    R0 = #{id => axi_db:nuevo_id(), fecha => axi_db:ahora(), texto_original => Texto},

    %% Fase 1: normalizador
    Normalizado = normalizador:normalizar(Texto),
    fase(Traza, "1. Normalizador", Normalizado),

    %% Fase 2: analizador léxico (AFD). También se mira el texto
    %% original para saber si traía signos de interrogación.
    {ok, Tokens} = lexer_es:analizar(Normalizado),
    {ok, TokensOriginal} = lexer_es:analizar(Texto),
    HaySigno = lists:any(fun({signo, S, _}) -> S =:= "?" orelse S =:= "¿";
                            (_) -> false end, TokensOriginal),
    fase(Traza, "2. Analizador léxico (tokens con posición)", Tokens),

    %% Fase 3: corrector ortográfico sobre los tokens de tipo palabra
    Revision = [{P, revisar(P)} || {T, P, _} <- Tokens, T =:= palabra],
    Correcciones = [{P, C} || {P, {corregida, C}} <- Revision],
    fase(Traza, "3. Corrector (original -> corregida)", Correcciones),
    R1 = R0#{texto_normalizado => Normalizado, tokens => Tokens,
             correcciones => Correcciones},

    %% Si hay palabras desconocidas o ambiguas se rechaza antes de analizar sintaxis
    Resultado = case [Problema || {P, Res} <- Revision, Problema <- problema(P, Res)] of
        [Problema | _] ->
            rechazar(R1, Problema);
        [] ->
            Palabras = [palabra_final(T, P, Revision) || {T, P, _} <- Tokens,
                                                         T =:= palabra orelse T =:= numero],
            %% Fases 4, 5 y 6: morfología, sintaxis y representación intermedia
            case parser_es:analizar_palabras(Palabras, HaySigno) of
                {error, Motivo} ->
                    fase(Traza, "4-5. Analizador sintáctico", {error, Motivo}),
                    rechazar(R1, Motivo);
                {ok, IR} ->
                    fase(Traza, "4. Morfología del verbo", maps:get(verbo, IR)),
                    fase(Traza, "5-6. Árbol (representación intermedia)", IR),
                    traducir_ir(R1#{ir => IR}, IR, Traza)
            end
    end,
    ok = axi_db:insertar(pregunta, Resultado),
    {ok, Resultado}.

revisar(P) -> corrector:corregir(P).

problema(P, {desconocida, _}) -> [{palabra_desconocida, P}];
problema(P, {ambigua, _, Ops}) -> [{palabra_ambigua, P, Ops}];
problema(_, _) -> [].

%% Obtiene la forma final de cada token tras pasar por el corrector.
palabra_final(numero, P, _) -> P;
palabra_final(palabra, P, Revision) ->
    case proplists:get_value(P, Revision) of
        {corregida, C} -> C;
        {correcta, C} -> C;
        _ -> P
    end.

%% Construye el registro de rechazo con su explicación legible para ambas lenguas.
rechazar(R, Motivo) ->
    Explicacion = axi_explicar:texto(Motivo),
    R#{estado => rechazada, explicacion => Explicacion,
       kethari => #{estado => no_generada, explicacion => Explicacion},
       ozh => #{estado => no_generada, explicacion => Explicacion}}.

%% Fases 7 y 8: generar en cada lengua y validar antes de aprobar.
traducir_ir(R, IR, Traza) ->
    K = generar_y_validar(kethari, generador_kethari:generar(IR), IR, Traza),
    O = generar_y_validar(ozh, generador_ozh:generar(IR), IR, Traza),
    case {maps:get(estado, K), maps:get(estado, O)} of
        {aprobada, aprobada} ->
            R#{estado => aprobada, kethari => K, ozh => O};
        _ ->
            %% Siempre se transmite a las dos lenguas: si una falla, no sale.
            Motivos = [maps:get(explicacion, X) || X <- [K, O], maps:get(estado, X) =/= aprobada],
            R#{estado => no_aprobada, explicacion => string:join(Motivos, " / "),
               kethari => K, ozh => O}
    end.

%% Pasa el texto generado por validador_alien y comprueba coherencia con la IR.
generar_y_validar(Lengua, {error, Motivo}, _IR, Traza) ->
    fase(Traza, "7. Generador " ++ axi_explicar:lengua(Lengua), {error, Motivo}),
    #{estado => no_generada, explicacion => axi_explicar:texto(Motivo)};
generar_y_validar(Lengua, {ok, Texto, Usadas}, IR, Traza) ->
    fase(Traza, "7. Generador " ++ axi_explicar:lengua(Lengua), Texto),
    Validacion = case validador_alien:validar(Lengua, Texto) of
        {ok, Leido} -> coincide(Lengua, Leido, IR);
        Error -> Error
    end,
    fase(Traza, "8. Validador " ++ axi_explicar:lengua(Lengua), Validacion),
    case Validacion of
        {ok, _} ->
            #{estado => aprobada, texto => Texto, significados => Usadas};
        {error, Motivo} ->
            #{estado => rechazada_por_validador, texto => Texto, significados => Usadas,
              explicacion => axi_explicar:texto(Motivo)}
    end.

%% Lo que leyó el validador debe decir lo mismo que la pregunta:
%% mismo tipo (pregunta o no), misma negación y mismo tiempo.
coincide(Lengua, Leido, IR) ->
    Esperado = #{pregunta => maps:get(tipo, IR) =:= pregunta,
                 negacion => maps:get(negacion, IR),
                 tiempo => maps:get(tiempo, maps:get(verbo, IR))},
    Diferencias = [{C, V, maps:get(C, Leido)} || {C, V} <- maps:to_list(Esperado),
                                                 maps:get(C, Leido) =/= V],
    case Diferencias of
        [] -> {ok, Leido};
        [{C, V, L} | _] -> {error, {no_coincide_con_la_pregunta, Lengua, C, V, L}}
    end.

%% Imprime el estado intermedio de una fase cuando el modo traza está activo.
fase(false, _, _) -> ok;
fase(true, Nombre, Valor) ->
    io:format("~n[~ts]~n  ~tp~n", [Nombre, Valor]).