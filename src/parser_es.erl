%% ============================================================
%% parser_es: analizador sintáctico descendente recursivo del español.
%%
%% Implementa la gramática de docs/BNF.md. Cada no terminal de la BNF
%% es una función de este módulo (oracion, sintagma_nominal, ...).
%% Recibe las palabras ya normalizadas y corregidas, y produce la
%% representación intermedia (IR): un árbol que describe la pregunta
%% sin depender de ninguna lengua (ver docs/BNF.md, sección IR).
%%
%% Cada función devuelve:
%%   {ok, Resultado, PalabrasQueQuedan}   si reconoce su parte
%%   nada                                  si esa parte no aparece
%%   {error, Motivo}                       si la frase no cumple la BNF
%% ============================================================
-module(parser_es).
-export([analizar/1, analizar_palabras/2]).

%% Atajo: normaliza, separa en tokens, corrige y analiza.
%% (El traductor hace estas fases por separado para poder mostrarlas.)
analizar(Texto) ->
    Normalizado = normalizador:normalizar(Texto),
    {ok, Tokens} = lexer_es:analizar(Normalizado),
    {ok, Originales} = lexer_es:analizar(Texto),
    Signo = lists:any(fun({signo, S, _}) -> S =:= "?" orelse S =:= "¿";
                         (_) -> false end, Originales),
    Palabras = [P || {T, P, _} <- Tokens, T =:= palabra orelse T =:= numero],
    case corregir(Palabras, []) of
        {ok, Corregidas} -> analizar_palabras(Corregidas, Signo);
        Error -> Error
    end.

corregir([], Acc) -> {ok, lists:reverse(Acc)};
corregir([P | R], Acc) ->
    case es_numero(P) of
        true -> corregir(R, [P | Acc]);
        false ->
            case corrector:corregir(P) of
                {correcta, C} -> corregir(R, [C | Acc]);
                {corregida, C} -> corregir(R, [C | Acc]);
                {ambigua, _, Opciones} -> {error, {palabra_ambigua, P, Opciones}};
                _ -> {error, {palabra_desconocida, P}}
            end
    end.

%% ------------------------------------------------------------
%% <oracion> ::= [<interrogativo> [<sintagma_nominal>]] [<sujeto>]
%%               [no] <grupo_verbal> <postverbales>
%% ------------------------------------------------------------
analizar_palabras(Palabras, HaySignoPregunta) ->
    case sin_equivalente(Palabras) of
        {error, _} = Error -> Error;
        ok -> analizar_oracion(Palabras, HaySignoPregunta)
    end.

%% Palabras que el manual no permite traducir (preposiciones, conjunciones,
%% adverbios, "por qué"). Se detectan antes del análisis para explicar el
%% motivo exacto en vez de decir que la palabra no encaja.
sin_equivalente(["por", "que" | _]) ->
    {error, {interrogativo_sin_equivalente, "por qué"}};
sin_equivalente([P | Resto]) ->
    Categorias = [{C, R} || #{categoria := C, rasgos := R} <- axi_lexico:vocab(P)],
    case Categorias of
        [{"preposicion", ["sin_equivalente"]} | _] -> {error, {preposicion_sin_equivalente, P}};
        [{"conjuncion", _} | _] -> {error, {conjuncion_no_soportada, P}};
        [{"adverbio", _} | _] -> {error, {adverbio_sin_equivalente, P}};
        _ -> sin_equivalente(Resto)
    end;
sin_equivalente([]) -> ok.

analizar_oracion(Palabras, HaySignoPregunta) ->
    case oracion(Palabras) of
        {ok, Partes, []} -> construir_ir(Partes, HaySignoPregunta);
        {ok, _Partes, [Sobra | _]} -> {error, {no_se_pudo_analizar, Sobra}};
        {error, _} = E -> E
    end.

oracion(P0) ->
    {Inter, P1} = opcional(fun interrogativo/1, P0),
    case sn_interrogado(Inter, P1) of
        {error, _} = E -> E;
        {SnInter, P2} ->
            case opcional(fun sujeto/1, P2) of
                {error, _} = E -> E;
                {Sujeto, P3} ->
                    {Negacion, P4a} = opcional(fun negacion/1, P3),
                    {Clitico, P4} = opcional(fun clitico/1, P4a),
                    case grupo_verbal(P4) of
                        {ok, Verbo, P5} ->
                            case postverbales(P5, []) of
                                {ok, Post, P6} ->
                                    {ok, #{interrogativo => Inter,
                                           sn_interrogado => SnInter,
                                           sujeto => Sujeto,
                                           negacion => Negacion =/= ninguno,
                                           clitico => Clitico,
                                           verbo => Verbo,
                                           postverbales => Post}, P6};
                                {error, _} = E -> E
                            end;
                        nada -> {error, verbo_no_reconocido};
                        {error, _} = E -> E
                    end
            end
    end.

%% Aplica una regla; si la parte no aparece devuelve "ninguno".
opcional(Regla, Palabras) ->
    case Regla(Palabras) of
        {ok, R, Resto} -> {R, Resto};
        nada -> {ninguno, Palabras};
        {error, _} = E -> E
    end.

%% ------------------------------------------------------------
%% <interrogativo> ::= [a] que | cuando | donde | cuantos | quien
%% ------------------------------------------------------------
interrogativo(["a", P | Resto]) ->
    case base_interrogativa(P) of
        {ok, Base} -> {ok, #{concepto => Base, con_a => true}, Resto};
        nada -> nada
    end;
interrogativo([P | Resto]) ->
    case base_interrogativa(P) of
        {ok, Base} -> {ok, #{concepto => Base, con_a => false}, Resto};
        nada -> nada
    end;
interrogativo([]) -> nada.

base_interrogativa(P) ->
    case [R || #{categoria := "interrogativo", rasgos := [R]} <- axi_lexico:vocab(P)] of
        [Base | _] -> {ok, Base};
        [] -> nada
    end.

%% "cuántos ciclos": el interrogativo puede llevar un sustantivo; su
%% cantidad es justamente lo que se pregunta.
sn_interrogado(#{concepto := "cuantos"}, Palabras) ->
    case sintagma_nominal(Palabras) of
        {ok, SN, Resto} -> {SN#{cantidad => interrogativa, plural => true}, Resto};
        nada -> {ninguno, Palabras};
        {error, _} = E -> E
    end;
sn_interrogado(_, Palabras) -> {ninguno, Palabras}.

%% ------------------------------------------------------------
%% <sujeto> ::= <sintagma_nominal> | <pronombre>
%% Se intenta primero el sintagma nominal para que "el planeta" o
%% "tu planeta" no se confundan con los pronombres "él" y "tú".
%% ------------------------------------------------------------
sujeto(Palabras) ->
    case sintagma_nominal(Palabras) of
        {ok, _, _} = Ok -> Ok;
        {error, _} = E -> E;
        nada -> pronombre(Palabras)
    end.

%% <pronombre> ::= yo | tu | usted | el | ella | nosotros | ... | ellas
pronombre([P | Resto]) ->
    case [R || #{categoria := "pronombre", rasgos := R} <- axi_lexico:vocab(P)] of
        [[Persona, Numero] | _] ->
            {ok, #{clase => pronombre, concepto => P,
                   persona => list_to_atom(Persona),
                   numero => list_to_atom(Numero)}, Resto};
        [] -> nada
    end;
pronombre([]) -> nada.

%% <negacion> ::= no
negacion(["no" | Resto]) -> {ok, no, Resto};
negacion(_) -> nada.

%% <clitico> ::= nos | me | te   (objeto delante del verbo: "ustedes nos escuchan")
clitico([P | Resto]) ->
    case [R || #{categoria := "clitico", rasgos := [R]} <- axi_lexico:vocab(P)] of
        [Pronombre | _] ->
            case pronombre([Pronombre]) of
                {ok, X, []} -> {ok, X, Resto};
                _ -> nada
            end;
        [] -> nada
    end;
clitico([]) -> nada.

%% ------------------------------------------------------------
%% <sintagma_nominal> ::= [<articulo>] [<posesivo>] [<cantidad>]
%%                        <sustantivo> [<adjetivo>]
%% ------------------------------------------------------------
sintagma_nominal(P0) ->
    {_Articulo, P1} = opcional(fun articulo/1, P0),
    {Poseedor, P2} = opcional(fun posesivo/1, P1),
    {Cantidad, P3} = opcional(fun cantidad/1, P2),
    case sustantivo(P3) of
        {ok, {Lema, Numero}, P4} ->
            {Adjetivo, P5} = opcional(fun adjetivo/1, P4),
            Concepto = case Adjetivo of
                ninguno -> Lema;
                Adj -> Lema ++ " " ++ Adj
            end,
            Plural = Numero =:= plural orelse
                     (is_integer(Cantidad) andalso Cantidad > 1),
            case {Cantidad, Numero} of
                {1, plural} -> {error, {cantidad_no_concuerda, 1, Lema}};
                {N, singular} when is_integer(N), N > 1 ->
                    {error, {cantidad_no_concuerda, N, Lema}};
                _ ->
                    {ok, #{clase => nominal, concepto => Concepto,
                           plural => Plural, cantidad => Cantidad,
                           poseedor => Poseedor}, P5}
            end;
        nada -> nada
    end.

articulo([P | Resto]) ->
    case [x || #{categoria := "articulo"} <- axi_lexico:vocab(P)] of
        [_ | _] -> {ok, P, Resto};
        [] -> nada
    end;
articulo([]) -> nada.

%% <posesivo> ::= mi | tu | su | nuestro | ...  (rasgo: pronombre del poseedor)
posesivo([P | Resto]) ->
    case [R || #{categoria := "posesivo", rasgos := [R]} <- axi_lexico:vocab(P)] of
        [Poseedor | _] -> {ok, Poseedor, Resto};
        [] -> nada
    end;
posesivo([]) -> nada.

%% <cantidad> ::= <numero>   (el normalizador ya pasó "quince" a "15")
cantidad([P | Resto]) ->
    case es_numero(P) of
        true -> {ok, list_to_integer(P), Resto};
        false -> nada
    end;
cantidad([]) -> nada.

sustantivo([P | Resto]) ->
    case [R || #{categoria := "sustantivo", rasgos := R} <- axi_lexico:vocab(P)] of
        [[Lema, Numero] | _] -> {ok, {Lema, list_to_atom(Numero)}, Resto};
        [] -> nada
    end;
sustantivo([]) -> nada.

adjetivo([P | Resto]) ->
    case [R || #{categoria := "adjetivo", rasgos := [R]} <- axi_lexico:vocab(P)] of
        [Lema | _] -> {ok, Lema, Resto};
        [] -> nada
    end;
adjetivo([]) -> nada.

%% ------------------------------------------------------------
%% <grupo_verbal> ::= <forma_de_ir> a <infinitivo>   (futuro con "ir a")
%%                  | <verbo_conjugado>
%% ------------------------------------------------------------
grupo_verbal([P | Resto]) ->
    case morfologia:analizar_todas(P) of
        [] -> nada;
        Lecturas ->
            DeIr = [L || L = #{raiz := "ir"} <- Lecturas],
            case {DeIr, Resto} of
                {[#{persona := Pe, numero := N} | _], ["a", Inf | Resto2]} ->
                    case morfologia:es_infinitivo(Inf) of
                        true ->
                            {ok, #{forma => P ++ " a " ++ Inf, perifrasis_ir => true,
                                   lecturas => [#{raiz => Inf, persona => Pe,
                                                  numero => N, tiempo => futuro}]},
                             Resto2};
                        false -> {error, {infinitivo_no_reconocido, Inf}}
                    end;
                _ ->
                    {ok, #{forma => P, perifrasis_ir => false, lecturas => Lecturas},
                     Resto}
            end
    end;
grupo_verbal([]) -> nada.

%% ------------------------------------------------------------
%% <postverbales> ::= { <complemento> }      (máximo dos)
%% <complemento>  ::= a <sintagma_nominal> | a <pronombre>
%%                  | <sintagma_nominal> | <pronombre>
%% ------------------------------------------------------------
postverbales(Palabras, Acc) when length(Acc) >= 2 ->
    {ok, lists:reverse(Acc), Palabras};
postverbales(["a" | Resto], Acc) ->
    case sujeto(Resto) of
        {ok, X, Resto2} -> postverbales(Resto2, [{con_a, X} | Acc]);
        nada -> {error, {no_se_pudo_analizar, "a"}};
        {error, _} = E -> E
    end;
postverbales(Palabras, Acc) ->
    case sujeto(Palabras) of
        {ok, X, Resto} -> postverbales(Resto, [{sin_a, X} | Acc]);
        nada -> {ok, lists:reverse(Acc), Palabras};
        {error, _} = E -> E
    end.

%% ============================================================
%% Construcción de la representación intermedia
%% ============================================================
construir_ir(#{interrogativo := Inter, sn_interrogado := SnInter, sujeto := Pre,
               negacion := Negacion, verbo := Verbo, postverbales := Post,
               clitico := Clitico},
             HaySigno) ->
    Infinitivo = maps:get(raiz, hd(maps:get(lecturas, Verbo))),
    Intransitivo = axi_lexico:intransitivo(Infinitivo),
    %% Si "cuántos" trae su sustantivo, ese sustantivo ocupa el objeto y lo
    %% que va después del verbo es el sujeto ("¿cuántos años tiene su planeta?").
    SujetoDespues = Intransitivo orelse SnInter =/= ninguno,
    case asignar_postverbales(Post, Pre, Clitico, SujetoDespues, Inter) of
        {error, _} = E -> E;
        {Sujeto1, Objeto1} ->
            case asignar_sn_interrogado(SnInter, Sujeto1, Objeto1, Intransitivo) of
                {error, _} = E -> E;
                {Sujeto2, Objeto2} ->
                    case asignar_interrogativo(Inter, Sujeto2, Objeto2, Intransitivo) of
                        {error, _} = E -> E;
                        {InterIR, Sujeto3, Objeto3} ->
                            Lectura = elegir_lectura(maps:get(lecturas, Verbo), Sujeto3),
                            case sujeto_final(Sujeto3, Lectura) of
                                {error, _} = E -> E;
                                SujetoIR ->
                                    Tipo = tipo(HaySigno, Inter, Pre, Post),
                                    {ok, #{tipo => Tipo,
                                           interrogativo => InterIR,
                                           negacion => Negacion,
                                           verbo => #{concepto => maps:get(raiz, Lectura),
                                                      tiempo => maps:get(tiempo, Lectura),
                                                      persona => maps:get(persona, Lectura),
                                                      numero => maps:get(numero, Lectura),
                                                      forma => maps:get(forma, Verbo)},
                                           sujeto => SujetoIR,
                                           objeto => Objeto3}}
                            end
                    end
            end
    end.

%% Lo que va después del verbo puede ser sujeto u objeto.
%%  - con "a" delante: objeto ("vimos a ustedes")
%%  - pronombre: sujeto si todavía no hay ("¿es él...?"), si no, objeto
%%  - sustantivo: sujeto si el verbo es intransitivo y no hay sujeto
%%    ("llegan quince naves", "¿dónde está tu planeta?"); si no, objeto
asignar_postverbales([], Suj, Obj, _Intr, _Inter) -> {Suj, Obj};
asignar_postverbales([{con_a, X} | R], Suj, ninguno, Intr, Inter) ->
    asignar_postverbales(R, Suj, X, Intr, Inter);
asignar_postverbales([{sin_a, X = #{clase := pronombre}} | R], ninguno, Obj, Intr, Inter) ->
    asignar_postverbales(R, X, Obj, Intr, Inter);
asignar_postverbales([{sin_a, X = #{clase := nominal}} | R], ninguno, Obj, true, Inter)
  when not (is_map(Inter) andalso map_get(concepto, Inter) =:= "quien") ->
    asignar_postverbales(R, X, Obj, true, Inter);
asignar_postverbales([{_, X} | R], Suj, ninguno, Intr, Inter) ->
    asignar_postverbales(R, Suj, X, Intr, Inter);
asignar_postverbales([{_, X} | _], _Suj, _Obj, _Intr, _Inter) ->
    {error, {demasiados_complementos, maps:get(concepto, X)}}.

%% El sustantivo que acompaña a "cuántos" / "qué".
asignar_sn_interrogado(ninguno, Suj, Obj, _Intr) -> {Suj, Obj};
asignar_sn_interrogado(SN, ninguno, Obj, true) -> {SN, Obj};
asignar_sn_interrogado(SN, Suj, ninguno, _Intr) -> {Suj, SN};
asignar_sn_interrogado(SN, _Suj, _Obj, _Intr) ->
    {error, {demasiados_complementos, maps:get(concepto, SN)}}.

%% Papel del interrogativo en la frase.
asignar_interrogativo(ninguno, Suj, Obj, _Intr) ->
    {ninguno, Suj, Obj};
asignar_interrogativo(#{concepto := C}, Suj, Obj, _Intr)
  when C =:= "cuando"; C =:= "donde" ->
    {#{concepto => C, rol => adverbio}, Suj, Obj};
asignar_interrogativo(#{concepto := "cuantos"}, Suj, Obj, Intr) ->
    case pregunta_cantidad(Suj) orelse pregunta_cantidad(Obj) of
        true -> {#{concepto => "cuantos", rol => cantidad}, Suj, Obj};
        false -> rol_de_participante("cuantos", Suj, Obj, Intr)
    end;
asignar_interrogativo(#{concepto := "quien", con_a := true}, Suj, ninguno, _Intr) ->
    {#{concepto => "quien", rol => objeto}, Suj, interrogado("quien")};
asignar_interrogativo(#{concepto := "quien"}, ninguno, Obj, _Intr) ->
    {#{concepto => "quien", rol => sujeto}, interrogado("quien"), Obj};
asignar_interrogativo(#{concepto := C}, Suj, Obj, Intr) ->
    rol_de_participante(C, Suj, Obj, Intr).

%% "qué" sin sustantivo (y "cuántos" solo) ocupa el hueco que falte.
rol_de_participante(C, ninguno, Obj, true) ->
    {#{concepto => C, rol => sujeto}, interrogado(C), Obj};
rol_de_participante(C, Suj, ninguno, _Intr) ->
    {#{concepto => C, rol => objeto}, Suj, interrogado(C)};
rol_de_participante(C, ninguno, Obj, _Intr) ->
    {#{concepto => C, rol => sujeto}, interrogado(C), Obj};
rol_de_participante(C, _Suj, _Obj, _Intr) ->
    {error, {interrogativo_sin_lugar, C}}.

pregunta_cantidad(#{cantidad := interrogativa}) -> true;
pregunta_cantidad(_) -> false.

interrogado(C) -> #{clase => interrogativo, concepto => C}.

%% Si la forma verbal es ambigua ("llego": yo llego / él llegó), se
%% elige la lectura que concuerda con el sujeto.
elegir_lectura([Unica], _Sujeto) -> Unica;
elegir_lectura(Lecturas, Sujeto) ->
    {Persona, Numero} = case Sujeto of
        #{clase := pronombre, persona := P, numero := N} -> {P, N};
        #{clase := nominal, plural := true} -> {tercera, plural};
        #{clase := nominal} -> {tercera, singular};
        #{clase := interrogativo} -> {tercera, singular};
        ninguno -> {cualquiera, cualquiera}
    end,
    case [L || L = #{persona := P, numero := N} <- Lecturas,
               P =:= Persona, N =:= Numero] of
        [L | _] -> L;
        [] -> hd(Lecturas)
    end.

%% El sujeto omitido se deduce de la persona y el número del verbo.
sujeto_final(ninguno, #{persona := P, numero := N}) ->
    case axi_lexico:sujeto_omitido(P, N) of
        {ok, Pronombre} ->
            #{clase => pronombre, concepto => Pronombre, persona => P,
              numero => N, explicito => false};
        Error -> Error
    end;
sujeto_final(S = #{clase := pronombre}, _) -> S#{explicito => true};
sujeto_final(S, _) -> S.

%% Pregunta si: hay signo de interrogación, hay palabra interrogativa,
%% o el sujeto pronominal va después del verbo ("¿quieren ustedes paz?").
tipo(true, _, _, _) -> pregunta;
tipo(_, Inter, _, _) when Inter =/= ninguno -> pregunta;
tipo(_, _, ninguno, [{sin_a, #{clase := pronombre}} | _]) -> pregunta;
tipo(_, _, _, _) -> enunciado.

es_numero(P) ->
    P =/= [] andalso lists:all(fun(C) -> C >= $0 andalso C =< $9 end, P).
%% ============================================================
%% parser_es: analizador sintáctico descendente recursivo del español.
%%
%% Implementa la gramática de docs/BNF.md. Cada no terminal de la BNF
%% es una función de este módulo (oracion, sintagma_nominal, ...).
%% Recibe las palabras ya normalizadas y corregidas, y produce la
%% representación intermedia (IR): un árbol que describe la pregunta
%% sin depender de ninguna lengua (ver docs/BNF.md, sección IR).
%%
%% Cada función devuelve:
%%   {ok, Resultado, PalabrasQueQuedan}   si reconoce su parte
%%   nada                                  si esa parte no aparece
%%   {error, Motivo}                       si la frase no cumple la BNF
%% ============================================================
-module(parser_es).
-export([analizar/1, analizar_palabras/2]).

%% Atajo: normaliza, separa en tokens, corrige y analiza.
%% (El traductor hace estas fases por separado para poder mostrarlas.)
analizar(Texto) ->
    Normalizado = normalizador:normalizar(Texto),
    {ok, Tokens} = lexer_es:analizar(Normalizado),
    {ok, Originales} = lexer_es:analizar(Texto),
    Signo = lists:any(fun({signo, S, _}) -> S =:= "?" orelse S =:= "¿";
                         (_) -> false end, Originales),
    Palabras = [P || {T, P, _} <- Tokens, T =:= palabra orelse T =:= numero],
    case corregir(Palabras, []) of
        {ok, Corregidas} -> analizar_palabras(Corregidas, Signo);
        Error -> Error
    end.

corregir([], Acc) -> {ok, lists:reverse(Acc)};
corregir([P | R], Acc) ->
    case es_numero(P) of
        true -> corregir(R, [P | Acc]);
        false ->
            case corrector:corregir(P) of
                {correcta, C} -> corregir(R, [C | Acc]);
                {corregida, C} -> corregir(R, [C | Acc]);
                {ambigua, _, Opciones} -> {error, {palabra_ambigua, P, Opciones}};
                _ -> {error, {palabra_desconocida, P}}
            end
    end.

%% ------------------------------------------------------------
%% <oracion> ::= [<interrogativo> [<sintagma_nominal>]] [<sujeto>]
%%               [no] <grupo_verbal> <postverbales>
%% ------------------------------------------------------------
analizar_palabras(Palabras, HaySignoPregunta) ->
    case sin_equivalente(Palabras) of
        {error, _} = Error -> Error;
        ok -> analizar_oracion(Palabras, HaySignoPregunta)
    end.

%% Palabras que el manual no permite traducir (preposiciones, conjunciones,
%% adverbios, "por qué"). Se detectan antes del análisis para explicar el
%% motivo exacto en vez de decir que la palabra no encaja.
sin_equivalente(["por", "que" | _]) ->
    {error, {interrogativo_sin_equivalente, "por qué"}};
sin_equivalente([P | Resto]) ->
    Categorias = [{C, R} || #{categoria := C, rasgos := R} <- axi_lexico:vocab(P)],
    case Categorias of
        [{"preposicion", ["sin_equivalente"]} | _] -> {error, {preposicion_sin_equivalente, P}};
        [{"conjuncion", _} | _] -> {error, {conjuncion_no_soportada, P}};
        [{"adverbio", _} | _] -> {error, {adverbio_sin_equivalente, P}};
        _ -> sin_equivalente(Resto)
    end;
sin_equivalente([]) -> ok.

analizar_oracion(Palabras, HaySignoPregunta) ->
    case oracion(Palabras) of
        {ok, Partes, []} -> construir_ir(Partes, HaySignoPregunta);
        {ok, _Partes, [Sobra | _]} -> {error, {no_se_pudo_analizar, Sobra}};
        {error, _} = E -> E
    end.

oracion(P0) ->
    {Inter, P1} = opcional(fun interrogativo/1, P0),
    case sn_interrogado(Inter, P1) of
        {error, _} = E -> E;
        {SnInter, P2} ->
            case opcional(fun sujeto/1, P2) of
                {error, _} = E -> E;
                {Sujeto, P3} ->
                    {Negacion, P4a} = opcional(fun negacion/1, P3),
                    {Clitico, P4} = opcional(fun clitico/1, P4a),
                    case grupo_verbal(P4) of
                        {ok, Verbo, P5} ->
                            case postverbales(P5, []) of
                                {ok, Post, P6} ->
                                    {ok, #{interrogativo => Inter,
                                           sn_interrogado => SnInter,
                                           sujeto => Sujeto,
                                           negacion => Negacion =/= ninguno,
                                           clitico => Clitico,
                                           verbo => Verbo,
                                           postverbales => Post}, P6};
                                {error, _} = E -> E
                            end;
                        nada -> {error, verbo_no_reconocido};
                        {error, _} = E -> E
                    end
            end
    end.

%% Aplica una regla; si la parte no aparece devuelve "ninguno".
opcional(Regla, Palabras) ->
    case Regla(Palabras) of
        {ok, R, Resto} -> {R, Resto};
        nada -> {ninguno, Palabras};
        {error, _} = E -> E
    end.

%% ------------------------------------------------------------
%% <interrogativo> ::= [a] que | cuando | donde | cuantos | quien
%% ------------------------------------------------------------
interrogativo(["a", P | Resto]) ->
    case base_interrogativa(P) of
        {ok, Base} -> {ok, #{concepto => Base, con_a => true}, Resto};
        nada -> nada
    end;
interrogativo([P | Resto]) ->
    case base_interrogativa(P) of
        {ok, Base} -> {ok, #{concepto => Base, con_a => false}, Resto};
        nada -> nada
    end;
interrogativo([]) -> nada.

base_interrogativa(P) ->
    case [R || #{categoria := "interrogativo", rasgos := [R]} <- axi_lexico:vocab(P)] of
        [Base | _] -> {ok, Base};
        [] -> nada
    end.

%% "cuántos ciclos": el interrogativo puede llevar un sustantivo; su
%% cantidad es justamente lo que se pregunta.
sn_interrogado(#{concepto := "cuantos"}, Palabras) ->
    case sintagma_nominal(Palabras) of
        {ok, SN, Resto} -> {SN#{cantidad => interrogativa, plural => true}, Resto};
        nada -> {ninguno, Palabras};
        {error, _} = E -> E
    end;
sn_interrogado(_, Palabras) -> {ninguno, Palabras}.

%% ------------------------------------------------------------
%% <sujeto> ::= <sintagma_nominal> | <pronombre>
%% Se intenta primero el sintagma nominal para que "el planeta" o
%% "tu planeta" no se confundan con los pronombres "él" y "tú".
%% ------------------------------------------------------------
sujeto(Palabras) ->
    case sintagma_nominal(Palabras) of
        {ok, _, _} = Ok -> Ok;
        {error, _} = E -> E;
        nada -> pronombre(Palabras)
    end.

%% <pronombre> ::= yo | tu | usted | el | ella | nosotros | ... | ellas
pronombre([P | Resto]) ->
    case [R || #{categoria := "pronombre", rasgos := R} <- axi_lexico:vocab(P)] of
        [[Persona, Numero] | _] ->
            {ok, #{clase => pronombre, concepto => P,
                   persona => list_to_atom(Persona),
                   numero => list_to_atom(Numero)}, Resto};
        [] -> nada
    end;
pronombre([]) -> nada.

%% <negacion> ::= no
negacion(["no" | Resto]) -> {ok, no, Resto};
negacion(_) -> nada.

%% <clitico> ::= nos | me | te   (objeto delante del verbo: "ustedes nos escuchan")
clitico([P | Resto]) ->
    case [R || #{categoria := "clitico", rasgos := [R]} <- axi_lexico:vocab(P)] of
        [Pronombre | _] ->
            case pronombre([Pronombre]) of
                {ok, X, []} -> {ok, X, Resto};
                _ -> nada
            end;
        [] -> nada
    end;
clitico([]) -> nada.

%% ------------------------------------------------------------
%% <sintagma_nominal> ::= [<articulo>] [<posesivo>] [<cantidad>]
%%                        <sustantivo> [<adjetivo>]
%% ------------------------------------------------------------
sintagma_nominal(P0) ->
    {_Articulo, P1} = opcional(fun articulo/1, P0),
    {Poseedor, P2} = opcional(fun posesivo/1, P1),
    {Cantidad, P3} = opcional(fun cantidad/1, P2),
    case sustantivo(P3) of
        {ok, {Lema, Numero}, P4} ->
            {Adjetivo, P5} = opcional(fun adjetivo/1, P4),
            Concepto = case Adjetivo of
                ninguno -> Lema;
                Adj -> Lema ++ " " ++ Adj
            end,
            Plural = Numero =:= plural orelse
                     (is_integer(Cantidad) andalso Cantidad > 1),
            case {Cantidad, Numero} of
                {1, plural} -> {error, {cantidad_no_concuerda, 1, Lema}};
                {N, singular} when is_integer(N), N > 1 ->
                    {error, {cantidad_no_concuerda, N, Lema}};
                _ ->
                    {ok, #{clase => nominal, concepto => Concepto,
                           plural => Plural, cantidad => Cantidad,
                           poseedor => Poseedor}, P5}
            end;
        nada -> nada
    end.

articulo([P | Resto]) ->
    case [x || #{categoria := "articulo"} <- axi_lexico:vocab(P)] of
        [_ | _] -> {ok, P, Resto};
        [] -> nada
    end;
articulo([]) -> nada.

%% <posesivo> ::= mi | tu | su | nuestro | ...  (rasgo: pronombre del poseedor)
posesivo([P | Resto]) ->
    case [R || #{categoria := "posesivo", rasgos := [R]} <- axi_lexico:vocab(P)] of
        [Poseedor | _] -> {ok, Poseedor, Resto};
        [] -> nada
    end;
posesivo([]) -> nada.

%% <cantidad> ::= <numero>   (el normalizador ya pasó "quince" a "15")
cantidad([P | Resto]) ->
    case es_numero(P) of
        true -> {ok, list_to_integer(P), Resto};
        false -> nada
    end;
cantidad([]) -> nada.

sustantivo([P | Resto]) ->
    case [R || #{categoria := "sustantivo", rasgos := R} <- axi_lexico:vocab(P)] of
        [[Lema, Numero] | _] -> {ok, {Lema, list_to_atom(Numero)}, Resto};
        [] -> nada
    end;
sustantivo([]) -> nada.

adjetivo([P | Resto]) ->
    case [R || #{categoria := "adjetivo", rasgos := [R]} <- axi_lexico:vocab(P)] of
        [Lema | _] -> {ok, Lema, Resto};
        [] -> nada
    end;
adjetivo([]) -> nada.

%% ------------------------------------------------------------
%% <grupo_verbal> ::= <forma_de_ir> a <infinitivo>   (futuro con "ir a")
%%                  | <verbo_conjugado>
%% ------------------------------------------------------------
grupo_verbal([P | Resto]) ->
    case morfologia:analizar_todas(P) of
        [] -> nada;
        Lecturas ->
            DeIr = [L || L = #{raiz := "ir"} <- Lecturas],
            case {DeIr, Resto} of
                {[#{persona := Pe, numero := N} | _], ["a", Inf | Resto2]} ->
                    case morfologia:es_infinitivo(Inf) of
                        true ->
                            {ok, #{forma => P ++ " a " ++ Inf, perifrasis_ir => true,
                                   lecturas => [#{raiz => Inf, persona => Pe,
                                                  numero => N, tiempo => futuro}]},
                             Resto2};
                        false -> {error, {infinitivo_no_reconocido, Inf}}
                    end;
                _ ->
                    {ok, #{forma => P, perifrasis_ir => false, lecturas => Lecturas},
                     Resto}
            end
    end;
grupo_verbal([]) -> nada.

%% ------------------------------------------------------------
%% <postverbales> ::= { <complemento> }      (máximo dos)
%% <complemento>  ::= a <sintagma_nominal> | a <pronombre>
%%                  | <sintagma_nominal> | <pronombre>
%% ------------------------------------------------------------
postverbales(Palabras, Acc) when length(Acc) >= 2 ->
    {ok, lists:reverse(Acc), Palabras};
postverbales(["a" | Resto], Acc) ->
    case sujeto(Resto) of
        {ok, X, Resto2} -> postverbales(Resto2, [{con_a, X} | Acc]);
        nada -> {error, {no_se_pudo_analizar, "a"}};
        {error, _} = E -> E
    end;
postverbales(Palabras, Acc) ->
    case sujeto(Palabras) of
        {ok, X, Resto} -> postverbales(Resto, [{sin_a, X} | Acc]);
        nada -> {ok, lists:reverse(Acc), Palabras};
        {error, _} = E -> E
    end.

%% ============================================================
%% Construcción de la representación intermedia
%% ============================================================
construir_ir(#{interrogativo := Inter, sn_interrogado := SnInter, sujeto := Pre,
               negacion := Negacion, verbo := Verbo, postverbales := Post,
               clitico := Clitico},
             HaySigno) ->
    Infinitivo = maps:get(raiz, hd(maps:get(lecturas, Verbo))),
    Intransitivo = axi_lexico:intransitivo(Infinitivo),
    %% Si "cuántos" trae su sustantivo, ese sustantivo ocupa el objeto y lo
    %% que va después del verbo es el sujeto ("¿cuántos años tiene su planeta?").
    SujetoDespues = Intransitivo orelse SnInter =/= ninguno,
    case asignar_postverbales(Post, Pre, Clitico, SujetoDespues, Inter) of
        {error, _} = E -> E;
        {Sujeto1, Objeto1} ->
            case asignar_sn_interrogado(SnInter, Sujeto1, Objeto1, Intransitivo) of
                {error, _} = E -> E;
                {Sujeto2, Objeto2} ->
                    case asignar_interrogativo(Inter, Sujeto2, Objeto2, Intransitivo) of
                        {error, _} = E -> E;
                        {InterIR, Sujeto3, Objeto3} ->
                            Lectura = elegir_lectura(maps:get(lecturas, Verbo), Sujeto3),
                            case sujeto_final(Sujeto3, Lectura) of
                                {error, _} = E -> E;
                                SujetoIR ->
                                    Tipo = tipo(HaySigno, Inter, Pre, Post),
                                    {ok, #{tipo => Tipo,
                                           interrogativo => InterIR,
                                           negacion => Negacion,
                                           verbo => #{concepto => maps:get(raiz, Lectura),
                                                      tiempo => maps:get(tiempo, Lectura),
                                                      persona => maps:get(persona, Lectura),
                                                      numero => maps:get(numero, Lectura),
                                                      forma => maps:get(forma, Verbo)},
                                           sujeto => SujetoIR,
                                           objeto => Objeto3}}
                            end
                    end
            end
    end.

%% Lo que va después del verbo puede ser sujeto u objeto.
%%  - con "a" delante: objeto ("vimos a ustedes")
%%  - pronombre: sujeto si todavía no hay ("¿es él...?"), si no, objeto
%%  - sustantivo: sujeto si el verbo es intransitivo y no hay sujeto
%%    ("llegan quince naves", "¿dónde está tu planeta?"); si no, objeto
asignar_postverbales([], Suj, Obj, _Intr, _Inter) -> {Suj, Obj};
asignar_postverbales([{con_a, X} | R], Suj, ninguno, Intr, Inter) ->
    asignar_postverbales(R, Suj, X, Intr, Inter);
asignar_postverbales([{sin_a, X = #{clase := pronombre}} | R], ninguno, Obj, Intr, Inter) ->
    asignar_postverbales(R, X, Obj, Intr, Inter);
asignar_postverbales([{sin_a, X = #{clase := nominal}} | R], ninguno, Obj, true, Inter)
  when not (is_map(Inter) andalso map_get(concepto, Inter) =:= "quien") ->
    asignar_postverbales(R, X, Obj, true, Inter);
asignar_postverbales([{_, X} | R], Suj, ninguno, Intr, Inter) ->
    asignar_postverbales(R, Suj, X, Intr, Inter);
asignar_postverbales([{_, X} | _], _Suj, _Obj, _Intr, _Inter) ->
    {error, {demasiados_complementos, maps:get(concepto, X)}}.

%% El sustantivo que acompaña a "cuántos" / "qué".
asignar_sn_interrogado(ninguno, Suj, Obj, _Intr) -> {Suj, Obj};
asignar_sn_interrogado(SN, ninguno, Obj, true) -> {SN, Obj};
asignar_sn_interrogado(SN, Suj, ninguno, _Intr) -> {Suj, SN};
asignar_sn_interrogado(SN, _Suj, _Obj, _Intr) ->
    {error, {demasiados_complementos, maps:get(concepto, SN)}}.

%% Papel del interrogativo en la frase.
asignar_interrogativo(ninguno, Suj, Obj, _Intr) ->
    {ninguno, Suj, Obj};
asignar_interrogativo(#{concepto := C}, Suj, Obj, _Intr)
  when C =:= "cuando"; C =:= "donde" ->
    {#{concepto => C, rol => adverbio}, Suj, Obj};
asignar_interrogativo(#{concepto := "cuantos"}, Suj, Obj, Intr) ->
    case pregunta_cantidad(Suj) orelse pregunta_cantidad(Obj) of
        true -> {#{concepto => "cuantos", rol => cantidad}, Suj, Obj};
        false -> rol_de_participante("cuantos", Suj, Obj, Intr)
    end;
asignar_interrogativo(#{concepto := "quien", con_a := true}, Suj, ninguno, _Intr) ->
    {#{concepto => "quien", rol => objeto}, Suj, interrogado("quien")};
asignar_interrogativo(#{concepto := "quien"}, ninguno, Obj, _Intr) ->
    {#{concepto => "quien", rol => sujeto}, interrogado("quien"), Obj};
asignar_interrogativo(#{concepto := C}, Suj, Obj, Intr) ->
    rol_de_participante(C, Suj, Obj, Intr).

%% "qué" sin sustantivo (y "cuántos" solo) ocupa el hueco que falte.
rol_de_participante(C, ninguno, Obj, true) ->
    {#{concepto => C, rol => sujeto}, interrogado(C), Obj};
rol_de_participante(C, Suj, ninguno, _Intr) ->
    {#{concepto => C, rol => objeto}, Suj, interrogado(C)};
rol_de_participante(C, ninguno, Obj, _Intr) ->
    {#{concepto => C, rol => sujeto}, interrogado(C), Obj};
rol_de_participante(C, _Suj, _Obj, _Intr) ->
    {error, {interrogativo_sin_lugar, C}}.

pregunta_cantidad(#{cantidad := interrogativa}) -> true;
pregunta_cantidad(_) -> false.

interrogado(C) -> #{clase => interrogativo, concepto => C}.

%% Si la forma verbal es ambigua ("llego": yo llego / él llegó), se
%% elige la lectura que concuerda con el sujeto.
elegir_lectura([Unica], _Sujeto) -> Unica;
elegir_lectura(Lecturas, Sujeto) ->
    {Persona, Numero} = case Sujeto of
        #{clase := pronombre, persona := P, numero := N} -> {P, N};
        #{clase := nominal, plural := true} -> {tercera, plural};
        #{clase := nominal} -> {tercera, singular};
        #{clase := interrogativo} -> {tercera, singular};
        ninguno -> {cualquiera, cualquiera}
    end,
    case [L || L = #{persona := P, numero := N} <- Lecturas,
               P =:= Persona, N =:= Numero] of
        [L | _] -> L;
        [] -> hd(Lecturas)
    end.

%% El sujeto omitido se deduce de la persona y el número del verbo.
sujeto_final(ninguno, #{persona := P, numero := N}) ->
    case axi_lexico:sujeto_omitido(P, N) of
        {ok, Pronombre} ->
            #{clase => pronombre, concepto => Pronombre, persona => P,
              numero => N, explicito => false};
        Error -> Error
    end;
sujeto_final(S = #{clase := pronombre}, _) -> S#{explicito => true};
sujeto_final(S, _) -> S.

%% Pregunta si: hay signo de interrogación, hay palabra interrogativa,
%% o el sujeto pronominal va después del verbo ("¿quieren ustedes paz?").
tipo(true, _, _, _) -> pregunta;
tipo(_, Inter, _, _) when Inter =/= ninguno -> pregunta;
tipo(_, _, ninguno, [{sin_a, #{clase := pronombre}} | _]) -> pregunta;
tipo(_, _, _, _) -> enunciado.

es_numero(P) ->
    P =/= [] andalso lists:all(fun(C) -> C >= $0 andalso C =< $9 end, P).
