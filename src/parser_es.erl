-module(parser_es).
-export([analizar/1]).

%% Parser descendente para la gramática documentada en docs/BNF.md.
analizar(Texto) ->
    Normalizada = normalizador:normalizar(Texto),
    case lexer_es:analizar(Normalizada) of
        {ok, Tokens} ->
            Palabras = [P || {palabra, P, _} <- Tokens] ++
                       [N || {numero, N, _} <- Tokens],
            signos_pregunta(Texto, Tokens, Palabras);
        Error -> Error
    end.

signos_pregunta(Texto, Tokens, Palabras) ->
    EsPregunta = lists:member($?, Texto) orelse lists:member($¿, Texto),
    case corregir_palabras(Palabras, []) of
        {ok, Corregidas} -> analizar_gramatica(Texto, Tokens, Corregidas,
                                              EsPregunta);
        Error -> Error
    end.

corregir_palabras([], Acum) -> {ok, lists:reverse(Acum)};
corregir_palabras([P | R], Acum) ->
    case es_numero(P) of
        true -> corregir_palabras(R, [P | Acum]);
        false ->
            case corrector:corregir(P) of
                {correcta, C} -> corregir_palabras(R, [C | Acum]);
                {corregida, C} -> corregir_palabras(R, [C | Acum]);
                {desconocida, _} -> {error, {palabra_desconocida, P}};
                Error -> {error, {error_corrector, P, Error}}
            end
    end.

analizar_gramatica(Texto, Tokens, Palabras0, EsPregunta0) ->
    {Interrogativo, RolInterrogativo, Palabras1} = sacar_interrogativo(Palabras0),
    EsPregunta = EsPregunta0 orelse Interrogativo =/= undefined,
    {Negada, Palabras2} = sacar_negacion(Palabras1),
    case encontrar_verbo(Palabras2) of
        {ok, Forma, Verbo, Prefijo, Infinitivo} ->
            {SujetoPronombre, RestoPronombres} = sacar_sujeto(Palabras2, Forma),
            {SujetoExplicito, Palabras3} = case SujetoPronombre of
                undefined -> sacar_sujeto_nominal(RestoPronombres, Forma, Infinitivo,
                                                  Verbo, Interrogativo,
                                                  RolInterrogativo);
                _ -> {SujetoPronombre, RestoPronombres}
            end,
            VerboIR = ajustar_verbo(Verbo, SujetoExplicito, Interrogativo,
                                    RolInterrogativo),
            Sujeto = sujeto_final(SujetoExplicito, VerboIR, Interrogativo,
                                  RolInterrogativo),
            case complemento(Palabras3, Forma, Infinitivo) of
                {ok, Complemento, Posesion} ->
                    {ok, #{tipo => case EsPregunta of true -> pregunta;
                                              false -> enunciado end,
                           interrogativo => Interrogativo,
                           rol_interrogativo => RolInterrogativo,
                           sujeto => Sujeto,
                           sujeto_explicito => SujetoExplicito =/= undefined,
                           negacion => Negada,
                           verbo => VerboIR,
                           forma_verbal => Forma,
                           infinitivo_futuro => Infinitivo,
                           prefijo_ir => Prefijo,
                           complemento => Complemento,
                           posesion => Posesion,
                           tokens => Tokens,
                           texto_normalizado => normalizador:normalizar(Texto)}};
                Error -> Error
            end;
        Error -> Error
    end.

sacar_interrogativo(["a", "quien" | R]) -> {"quien", objeto, R};
sacar_interrogativo([P | R]) ->
    case lists:member(P, ["que", "cuando", "donde", "cuantos", "quien"]) of
        true -> {P, case P of "quien" -> sujeto; "cuantos" -> cantidad;
                            _ -> objeto end, R};
        false -> {undefined, ninguno, [P | R]}
    end;
sacar_interrogativo([]) -> {undefined, ninguno, []}.

sacar_negacion(Palabras) ->
    case lists:member("no", Palabras) of
        true -> {true, lists:delete("no", Palabras)};
        false -> {false, Palabras}
    end.

encontrar_verbo(Palabras) ->
    encontrar_verbo(Palabras, Palabras).
encontrar_verbo([], _Todo) -> {error, verbo_no_reconocido};
encontrar_verbo(["a", Inf | R], Todo) ->
    case morfologia:analizar(Inf) of
        {ok, _} -> encontrar_verbo(R, Todo);
        _ -> encontrar_verbo_regular("a", Inf, R, Todo)
    end;
encontrar_verbo([P | R], Todo) ->
    case morfologia:analizar(P) of
        {ok, Datos} ->
            case Datos of
                #{raiz := "ir"} ->
                    case R of
                        ["a", Inf | _] ->
                            {ok, P, Datos#{raiz => infinitivo_objetivo(Inf),
                                           tiempo => futuro}, true, Inf};
                        _ -> {ok, P, Datos, false, undefined}
                    end;
                _ -> {ok, P, Datos, false, undefined}
            end;
        _ -> encontrar_verbo(R, Todo)
    end.

encontrar_verbo_regular("a", Inf, R, _Todo) ->
    case listas_infinitivos() of
        {ok, Infinitivos} ->
            case lists:member(Inf, Infinitivos) of
                true ->
                    Persona = tercera, Numero = singular,
                    {ok, Inf, #{raiz => Inf, persona => Persona,
                                numero => Numero, tiempo => futuro}, true, Inf};
                false -> encontrar_verbo(R, R)
            end;
        _ -> {error, verbo_no_reconocido}
    end.

listas_infinitivos() ->
    case file:read_file("data/verbos_es.txt") of
        {ok, B} -> {ok, [string:trim(L) || L <-
                            string:split(unicode:characters_to_list(B), "\n", all),
                            string:trim(L) =/= "", hd(string:trim(L)) =/= $#]};
        Error -> Error
    end.

infinitivo_objetivo(Inf) -> Inf.

sacar_sujeto(Palabras, Forma) ->
    Pronombres = ["yo", "tu", "usted", "el", "ella", "nosotros", "nosotras",
                  "ustedes", "ellos", "ellas"],
    AntesDelVerbo = lists:takewhile(fun(P) -> P =/= Forma end, Palabras),
    Candidatos = [P || P <- Palabras, lists:member(P, Pronombres),
                        not es_posesivo_delante(P, Palabras),
                        (P =/= "el" orelse lists:member("el", AntesDelVerbo)
                         orelse es_pronombre_el(Palabras))],
    case Candidatos of
        [P | _] -> {P, lists:delete(P, Palabras)};
        [] -> {undefined, Palabras}
    end.

sacar_sujeto_nominal(Palabras, Forma, Infinitivo, Verbo, Interrogativo, Rol) ->
    Raiz = maps:get(raiz, Verbo),
    Intransitivo = lists:member(Raiz, ["ser", "estar", "llegar", "venir"]) orelse
                   Infinitivo =/= undefined,
    case Intransitivo andalso not (Interrogativo =:= "quien" andalso Rol =:= sujeto) of
        false -> {undefined, Palabras};
        true ->
            Nombres = [P || P <- Palabras, P =/= Forma,
                            not es_numero(P),
                            not lists:member(P, articulos_y_posesivos()),
                            es_sustantivo(P)],
            case Nombres of
                [NombreOriginal | _] ->
                    Nombre = singularizar(NombreOriginal),
                    Reclamado = lists:member("reclamados", Palabras) orelse
                                lists:member("reclamadas", Palabras),
                    Lema = case {Nombre, Reclamado} of
                        {"territorio", true} -> "territorio reclamado";
                        _ -> Nombre
                    end,
                    Numero = case [N || N <- Palabras, es_numero(N)] of
                        [N | _] -> list_to_integer(N);
                        [] -> undefined
                    end,
                    Sujeto = #{lema => Lema,
                               plural => es_plural(Nombre, Palabras),
                               numero => Numero,
                               posesion => posesivo_en(Palabras)},
                    Restantes = [P || P <- Palabras, P =/= NombreOriginal,
                                      P =/= Forma,
                                      not lists:member(P, articulos_y_posesivos()),
                                      not es_numero(P),
                                      not es_adjetivo_reclamado(P)],
                    {Sujeto, Restantes};
                [] -> {undefined, Palabras}
            end
    end.

articulos_y_posesivos() ->
    ["el","la","los","las","un","una","unos","unas","tu","tus",
     "su","sus","mi","mis","nuestro","nuestra","nuestros","nuestras"].

es_sustantivo(P) ->
    case axi_lexico:buscar_es(singularizar(P)) of
        {ok, #{categoria := "sustantivo"}} -> true;
        _ -> false
    end.

es_adjetivo_reclamado(P) ->
    lists:member(P, ["reclamado","reclamados","reclamada","reclamadas"]).

es_pronombre_el(["es", "el", "un" | _]) -> true;
es_pronombre_el(["es", "el", "una" | _]) -> true;
es_pronombre_el(["esta", "el" ]) -> true;
es_pronombre_el(_) -> false.

es_posesivo_delante(P, Palabras) when P =:= "tu"; P =:= "tus";
                                      P =:= "su"; P =:= "sus" ->
    case siguiente_a(P, Palabras) of
        undefined -> false;
        Nombre ->
            case axi_lexico:buscar_es(singularizar(Nombre)) of
                {ok, #{categoria := "sustantivo"}} -> true;
                _ -> false
            end
    end;
es_posesivo_delante(_, _) -> false.

siguiente_a(P, [P, N | _]) -> N;
siguiente_a(P, [_ | R]) -> siguiente_a(P, R);
siguiente_a(_, []) -> undefined.

sujeto_final(undefined, Verbo, "quien", sujeto) ->
    Verbo;
sujeto_final(undefined, Verbo, _Interrogativo, _Rol) -> Verbo;
sujeto_final(P, _Verbo, _Interrogativo, _Rol) -> P.

ajustar_verbo(Verbo, undefined, "quien", sujeto) ->
    case Verbo of
        #{persona := primera, numero := singular, tiempo := presente} ->
            Verbo#{persona => tercera, numero => singular, tiempo => pasado};
        _ -> Verbo
    end;
ajustar_verbo(Verbo, _Sujeto, _Interrogativo, _Rol) -> Verbo.

complemento(Palabras, Forma, Infinitivo) ->
    Excluir = [Forma] ++ case Infinitivo of undefined -> []; I -> [I] end,
    Contenido = [P || P <- Palabras, not lists:member(P, Excluir),
        not lists:member(P, ["yo","tu","usted","el","ella","nosotros",
            "nosotras","ustedes","ellos","ellas","a","el","la","los",
            "las","un","una","unos","unas","no","que","cuando",
            "donde","cuantos","quien","tu","tus","nuestro","nuestra","nuestros",
            "nuestras","mi","mis","su","sus"])],
    Numero = case [N || N <- Contenido, es_numero(N)] of
        [N | _] -> list_to_integer(N);
        [] -> undefined
    end,
    Reclamado = lists:any(fun(P) -> lists:member(P, ["reclamado", "reclamados",
                                                     "reclamada", "reclamadas"])
                          end, Contenido),
    Nombres0 = [singularizar(P) || P <- Contenido, not es_numero(P),
                                      P =/= "reclamado", P =/= "reclamados",
                                      P =/= "reclamada", P =/= "reclamadas"],
    Nombres = case {Nombres0, Reclamado} of
        {["territorio" | R], true} -> ["territorio reclamado" | R];
        _ -> Nombres0
    end,
    case Nombres of
        [] -> {ok, undefined, posesivo_en(Palabras)};
        [Nombre | _] ->
            case axi_lexico:buscar_es(Nombre) of
                {ok, #{categoria := "sustantivo"}} ->
                    {ok, #{lema => Nombre, numero => Numero,
                           plural => es_plural(Nombre, Palabras)}, posesivo_en(Palabras)};
                {ok, _} -> {error, {no_es_sustantivo, Nombre}};
                _ -> {error, {sustantivo_no_registrado, Nombre}}
            end
    end.

posesivo_en(Palabras) ->
    case [P || P <- Palabras,
               lists:member(P, ["nuestro","nuestra","nuestros","nuestras",
                                "mi","mis","tu","tus","su","sus"])] of
        [P | _] -> P;
        [] -> undefined
    end.

es_plural(Nombre, Palabras) ->
    case Nombre of
        "territorio reclamado" -> lists:member("territorios", Palabras);
        _ -> lists:any(fun(P) -> P =:= Nombre ++ "s" orelse
                                 P =:= Nombre ++ "es" end, Palabras)
    end.

singularizar(P) ->
    case P of
        "naves" -> "nave";
        "estrellas" -> "estrella";
        "territorios" -> "territorio";
        "mundos" -> "mundo";
        "ciclos" -> "ciclo";
        "mensajes" -> "mensaje";
        "criaturas" -> "criatura";
        _ -> P
    end.

es_numero(P) ->
    try _ = list_to_integer(P), true catch _:_ -> false end.
