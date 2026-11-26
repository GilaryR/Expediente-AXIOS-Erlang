%% ============================================================
%% validador_alien: analizador léxico y sintáctico de Kethari y Ozh.
%%
%% Vuelve a leer una traducción ANTES de aprobarla (condición 2 de
%% Axios). Es independiente de los generadores: solo recibe el texto,
%% no la IR, y lo analiza con el léxico vigente y las marcas de la base.
%%
%% Gramáticas que reconoce (docs/BNF.md, sección "Validador"):
%%
%%  Kethari:
%%   <k_oracion>   ::= [<k_interrogativo>] { <k_sintagma> } <k_verbo> [ka]
%%   <k_sintagma>  ::= <k_pronombre> | [<k_pronombre>] [<k_numero>] <k_sustantivo>
%%   <k_verbo>     ::= [nu] <raiz_verbal> [ok | ime]
%%   <k_sustantivo>::= <raiz_nominal> [esh]
%%
%%  Ozh:
%%   <o_oracion>   ::= [ʔoka | venu] [ne] <o_verbo> <particula>
%%                     { <o_sintagma> } [<o_interrogativo>]
%%   <o_sintagma>  ::= <o_pronombre> | [<o_numero>] <o_sustantivo> [<o_pronombre>]
%%   <o_verbo>     ::= [ʔa] <raiz_verbal>
%%
%% Devuelve {ok, Rasgos} con lo que entendió (pregunta, negación,
%% tiempo...) o {error, Motivo}.
%% ============================================================
-module(validador_alien).
-export([validar/2, validar/3, tokens/2]).

%% Versión antigua (con IR): se ignora la IR para que el validador
%% sea independiente.
validar(Lengua, Texto, _IR) -> validar(Lengua, Texto).

%% Punto de entrada principal: tokeniza el texto y delega al parser de cada lengua.
validar(Lengua, Texto) ->
    case tokens(Lengua, Texto) of
        {ok, []} -> {error, frase_vacia};
        {ok, Tokens} ->
            case Lengua of
                kethari -> oracion_kethari(Tokens);
                ozh -> oracion_ozh(Tokens)
            end;
        Error -> Error
    end.

%% ============================================================
%% Analizador léxico: cada palabra se clasifica con el léxico vigente.
%% ============================================================
tokens(Lengua, Texto) ->
    Palabras = string:lexemes(string:lowercase(Texto), " \t\r\n"),
    Clasificadas = [{P, clasificar(Lengua, P)} || P <- Palabras],
    case [P || {P, desconocida} <- Clasificadas] of
        [] -> {ok, [T || {_, T} <- Clasificadas]};
        Desconocidas -> {error, {palabras_no_reconocidas, Lengua, Desconocidas}}
    end.

%% Evalúa las reglas morfológicas en orden de prioridad según la lengua.
clasificar(kethari, P) ->
    primera([fun() -> es_marca(kethari, particula_pregunta, P, ka) end,
             fun() -> por_categoria(kethari, P, "interrogativo", int) end,
             fun() -> numero(kethari, P) end,
             fun() -> por_categoria(kethari, P, "pronombre", pron) end,
             fun() -> sustantivo_kethari(P) end,
             fun() -> verbo_kethari(P) end]);
clasificar(ozh, P) ->
    primera([fun() -> es_marca(ozh, marca_pasado, P, {tiempo, pasado}) end,
             fun() -> es_marca(ozh, marca_futuro, P, {tiempo, futuro}) end,
             fun() -> es_marca(ozh, negacion, P, ne) end,
             fun() -> particula_ozh(P) end,
             fun() -> por_categoria(ozh, P, "interrogativo", int) end,
             fun() -> numero(ozh, P) end,
             fun() -> por_categoria(ozh, P, "pronombre", pron) end,
             fun() -> por_categoria(ozh, P, "sustantivo", sust) end,
             fun() -> verbo_ozh(P) end]).

%% Devuelve la primera clasificación que funcione.
primera([]) -> desconocida;
primera([F | R]) ->
    case F() of
        no -> primera(R);
        Token -> Token
    end.

es_marca(Lengua, Regla, P, Token) ->
    case axi_lexico:regla(Lengua, Regla) =:= P of
        true -> Token;
        false -> no
    end.

por_categoria(Lengua, P, Categoria, Tipo) ->
    case axi_lexico:buscar(Lengua, P, Categoria) of
        [#{significado := S} | _] -> {Tipo, P, S};
        [] -> no
    end.

numero(Lengua, P) ->
    case axi_numeros:leer(Lengua, P) of
        {ok, V} -> {num, P, V};
        error -> no
    end.

particula_ozh(P) ->
    case lists:member(P, axi_lexico:lista_regla(ozh, particulas)) of
        true -> {part, P};
        false -> no
    end.

%% Sustantivo Kethari: raíz o raíz + sufijo de plural.
sustantivo_kethari(P) ->
    Plural = axi_lexico:regla(kethari, sufijo_plural),
    case por_categoria(kethari, P, "sustantivo", sust) of
        {sust, _, S} -> {sust, P, S, singular};
        no ->
            case quitar_sufijo(Plural, P) of
                {ok, Base} ->
                    case por_categoria(kethari, Base, "sustantivo", sust) of
                        {sust, _, S} -> {sust, P, S, plural};
                        no -> no
                    end;
                no -> no
            end
    end.

%% Verbo Kethari: [negación] raíz [pasado | futuro].
verbo_kethari(P) ->
    Neg = axi_lexico:regla(kethari, prefijo_negacion),
    Sufijos = [{axi_lexico:regla(kethari, sufijo_futuro), futuro},
               {axi_lexico:regla(kethari, sufijo_pasado), pasado},
               {"", presente}],
    %% Genera las combinaciones posibles de prefijo negativo y sufijo temporal.
    Opciones = [{N, T, Base}
                || {SinNeg, N} <- [{P, false} | case quitar_prefijo(Neg, P) of
                                                    {ok, X} -> [{X, true}];
                                                    no -> []
                                                end],
                   {Suf, T} <- Sufijos,
                   {ok, Base} <- [quitar_sufijo(Suf, SinNeg)]],
    case [{verbo, P, S, T, N} || {N, T, Base} <- Opciones,
                                 #{significado := S} <- axi_lexico:buscar(kethari, Base, "verbo")] of
        [V | _] -> V;
        [] -> no
    end.

%% Verbo Ozh: [prefijo de pregunta] raíz.
verbo_ozh(P) ->
    Pre = axi_lexico:regla(ozh, prefijo_pregunta),
    case axi_lexico:buscar(ozh, P, "verbo") of
        [#{significado := S} | _] -> {verbo, P, S, false};
        [] ->
            case quitar_prefijo(Pre, P) of
                {ok, Base} ->
                    case axi_lexico:buscar(ozh, Base, "verbo") of
                        [#{significado := S} | _] -> {verbo, P, S, true};
                        [] -> no
                    end;
                no -> no
            end
    end.

%% Extrae la raíz verificando que quede al menos un carácter tras quitar el afijo.
quitar_sufijo("", P) -> {ok, P};
quitar_sufijo(Suf, P) ->
    case lists:suffix(Suf, P) andalso length(P) > length(Suf) of
        true -> {ok, lists:sublist(P, length(P) - length(Suf))};
        false -> no
    end.

quitar_prefijo(Pre, P) ->
    case lists:prefix(Pre, P) andalso length(P) > length(Pre) of
        true -> {ok, lists:nthtail(length(Pre), P)};
        false -> no
    end.

%% ============================================================
%% Analizador sintáctico de Kethari (descendente recursivo)
%% ============================================================

%% Valida el orden SOV de Kethari: interrogativo opcional, sintagmas, verbo al final y 'ka'.
oracion_kethari(T0) ->
    {Inter, T1} = case T0 of
        [{int, P, S} | R] -> {{P, S}, R};
        _ -> {ninguno, T0}
    end,
    case sintagmas_kethari(T1, []) of
        {error, _} = E -> E;
        {Sintagmas, T2} ->
            case T2 of
                [{verbo, _, _, Tiempo, Neg} | T3] ->
                    case T3 of
                        [] -> cerrar_kethari(Inter, Sintagmas, Tiempo, Neg, false);
                        [ka] -> cerrar_kethari(Inter, Sintagmas, Tiempo, Neg, true);
                        [Otro | _] -> {error, {kethari, palabra_despues_del_verbo, nombre(Otro)}}
                    end;
                [] -> {error, {kethari, falta_el_verbo_al_final}};
                [Otro | _] -> {error, {kethari, palabra_fuera_de_lugar, nombre(Otro)}}
            end
    end.

%% Comprueba coherencia de pregunta, presencia de sujeto (o "quien") y límite de sintagmas.
cerrar_kethari(Inter, Sintagmas, Tiempo, Neg, Ka) ->
    InterEsSujeto = case Inter of
        {_, "quien"} -> true;
        _ -> false
    end,
    if
        Inter =/= ninguno, not Ka ->
            {error, {kethari, pregunta_sin_particula_final}};
        Sintagmas =:= [], not InterEsSujeto ->
            {error, {kethari, falta_el_sujeto}};
        length(Sintagmas) > 2 ->
            {error, {kethari, demasiados_sintagmas}};
        true ->
            {ok, #{lengua => kethari, pregunta => Ka, negacion => Neg,
                   tiempo => Tiempo, sintagmas => length(Sintagmas),
                   interrogativo => case Inter of ninguno -> ninguno; {P, _} -> P end}}
    end.

%% <k_sintagma> ::= <k_pronombre> | [<k_pronombre>] [<k_numero>] <k_sustantivo>
sintagmas_kethari(T, Acc) ->
    case sintagma_kethari(T) of
        {ok, S, Resto} -> sintagmas_kethari(Resto, [S | Acc]);
        nada -> {lists:reverse(Acc), T};
        {error, _} = E -> E
    end.

sintagma_kethari([{pron, P, _} | R]) ->
    case R of
        [{num, _, _} | _] -> nominal_kethari(R, P);
        [{sust, _, _, _} | _] -> nominal_kethari(R, P);
        _ -> {ok, {pronombre, P}, R}
    end;
sintagma_kethari(T = [{num, _, _} | _]) -> nominal_kethari(T, ninguno);
sintagma_kethari(T = [{sust, _, _, _} | _]) -> nominal_kethari(T, ninguno);
sintagma_kethari(_) -> nada.

%% Verifica concordancia de número: si el cuantificador es > 1, el sustantivo debe ser plural.
nominal_kethari([{num, P, V} | R], Poseedor) ->
    case R of
        [{sust, S, _, Numero} | R2] ->
            case V > 1 andalso Numero =:= singular of
                true -> {error, {kethari, falta_plural_con_numero, P, S}};
                false -> {ok, {nominal, Poseedor, V, S}, R2}
            end;
        _ -> {error, {kethari, numero_sin_sustantivo, P}}
    end;
nominal_kethari([{sust, S, _, _} | R], Poseedor) ->
    {ok, {nominal, Poseedor, ninguno, S}, R}.

%% ============================================================
%% Analizador sintáctico de Ozh (descendente recursivo)
%% ============================================================

%% Valida el orden VSO de Ozh: tiempo, negación, verbo, partícula, sintagmas e interrogativo.
oracion_ozh(T0) ->
    {Tiempo, T1} = case T0 of
        [{tiempo, X} | R] -> {X, R};
        _ -> {presente, T0}
    end,
    {Neg, T2} = case T1 of
        [ne | R2] -> {true, R2};
        _ -> {false, T1}
    end,
    case T2 of
        [{verbo, _, _, Pregunta} | T3] ->
            case T3 of
                [{part, Particula} | T4] ->
                    case sintagmas_ozh(T4, []) of
                        {error, _} = E -> E;
                        {Sintagmas, T5} ->
                            case T5 of
                                [] -> cerrar_ozh(ninguno, Sintagmas, Tiempo, Neg, Pregunta, Particula);
                                [{int, P, S}] -> cerrar_ozh({P, S}, Sintagmas, Tiempo, Neg, Pregunta, Particula);
                                [Otro | _] -> {error, {ozh, palabra_fuera_de_lugar, nombre(Otro)}}
                            end
                    end;
                _ -> {error, {ozh, falta_particula_despues_del_verbo}}
            end;
        [] -> {error, {ozh, falta_el_verbo}};
        [Otro | _] -> {error, {ozh, se_esperaba_el_verbo, nombre(Otro)}}
    end.

%% Comprueba que todo interrogativo tenga prefijo verbal 'ʔa' y exista sujeto válido.
cerrar_ozh(Inter, Sintagmas, Tiempo, Neg, Pregunta, Particula) ->
    InterEsSujeto = case Inter of
        {_, "quien"} -> true;
        _ -> false
    end,
    if
        Inter =/= ninguno, not Pregunta ->
            {error, {ozh, interrogativo_sin_prefijo_en_el_verbo}};
        Sintagmas =:= [], not InterEsSujeto ->
            {error, {ozh, falta_el_sujeto}};
        length(Sintagmas) > 2 ->
            {error, {ozh, demasiados_sintagmas}};
        true ->
            {ok, #{lengua => ozh, pregunta => Pregunta, negacion => Neg,
                   tiempo => Tiempo, particula => Particula,
                   sintagmas => length(Sintagmas),
                   interrogativo => case Inter of ninguno -> ninguno; {P, _} -> P end}}
    end.

%% <o_sintagma> ::= <o_pronombre> | [<o_numero>] <o_sustantivo> [<o_pronombre>]
sintagmas_ozh(T, Acc) ->
    case sintagma_ozh(T) of
        {ok, S, Resto} -> sintagmas_ozh(Resto, [S | Acc]);
        nada -> {lists:reverse(Acc), T};
        {error, _} = E -> E
    end.

sintagma_ozh([{pron, P, _} | R]) -> {ok, {pronombre, P}, R};
sintagma_ozh([{num, P, V} | R]) ->
    case R of
        [{sust, S, _} | R2] -> poseedor_ozh(V, S, R2);
        _ -> {error, {ozh, numero_sin_sustantivo, P}}
    end;
sintagma_ozh([{sust, S, _} | R]) -> poseedor_ozh(ninguno, S, R);
sintagma_ozh(_) -> nada.

%% El poseedor va detrás del sustantivo ("thüm sha").
poseedor_ozh(V, S, [{pron, P, _} | R]) -> {ok, {nominal, V, S, P}, R};
poseedor_ozh(V, S, R) -> {ok, {nominal, V, S, ninguno}, R}.

%% Nombre de un token para los mensajes de error.
nombre(ka) -> "ka";
nombre(ne) -> "ne";
nombre({tiempo, T}) -> atom_to_list(T);
nombre({part, P}) -> P;
nombre(T) when is_tuple(T) -> element(2, T).