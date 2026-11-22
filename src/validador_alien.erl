-module(validador_alien).
-export([validar/3]).

%% Reanaliza el texto generado a partir del lexico y las reglas cargadas.
validar(Lengua, Texto, IR) ->
    Tokens = string:tokens(Texto, " \t\r\n"),
    case validar_lexico(Lengua, Tokens) of
        ok -> validar_estructura(Lengua, Tokens, IR);
        Error -> Error
    end.

validar_lexico(_Lengua, []) -> {error, frase_vacia};
validar_lexico(Lengua, Tokens) ->
    Desconocidos = [T || T <- Tokens, not token_conocido(Lengua, T)],
    case Desconocidos of
        [] -> ok;
        _ -> {error, {tokens_no_reconocidos, Desconocidos}}
    end.

token_conocido(_L, T) when T =:= "ka"; T =:= "nu"; T =:= "ne";
                            T =:= "tho"; T =:= "mar"; T =:= "zi";
                            T =:= "ʔoka"; T =:= "venu" -> true;
token_conocido(Lengua, T) ->
    base_conocida(Lengua, T) orelse verbo_conocido(Lengua, T) orelse
        numero_conocido(Lengua, T).

base_conocida(Lengua, T) ->
    case axi_lexico:buscar_alien(Lengua, T) of
        {ok, [_ | _]} -> true;
        _ ->
            case Lengua of
                kethari -> termina_plural_k(T);
                ozh -> false
            end
    end.

termina_plural_k(T) ->
    case lists:suffix("esh", T) of
        true -> base_conocida(kethari, lists:sublist(T, length(T) - 3));
        false -> false
    end.

verbo_conocido(Lengua, T) ->
    Base0 = case Lengua of
        kethari ->
            T1 = quitar_prefijo("nu", T),
            quitar_sufijos_k(T1);
        ozh ->
            T1 = quitar_prefijo("ʔa", T),
            T1
    end,
    case axi_lexico:buscar_alien(Lengua, Base0) of
        {ok, Ds} -> lists:any(fun(D) -> maps:get(categoria, D) =:= "verbo" end, Ds);
        _ -> false
    end.

quitar_sufijos_k(T) ->
    case lists:suffix("ime", T) of
        true -> lists:sublist(T, length(T) - 3);
        false -> case lists:suffix("ok", T) of
            true -> lists:sublist(T, length(T) - 2);
            false -> T
        end
    end.

quitar_prefijo(P, T) ->
    case lists:prefix(P, T) andalso length(T) > length(P) of
        true -> lists:nthtail(length(P), T);
        false -> T
    end.

numero_conocido(Lengua, T) ->
    case file:read_file("data/numeros_alien.txt") of
        {ok, B} ->
            Indice = case Lengua of kethari -> 2; ozh -> 3 end,
            Lineas = string:split(unicode:characters_to_list(B), "\n", all),
            Partes = string:split(T, "-", all),
            lists:all(fun(Parte) -> lists:any(fun(L) ->
                case string:split(string:trim(L), "|", all) of
                    [_V, K, O, _] -> (if Indice =:= 2 -> K; true -> O end) =:= Parte
                                  andalso Parte =/= "";
                    _ -> false
                end
            end, Lineas) end, Partes);
        _ -> false
    end.

validar_estructura(kethari, Tokens, IR) ->
    Q = maps:get(tipo, IR) =:= pregunta,
    Ka = lists:last(Tokens) =:= "ka",
    AntesCierre = case Ka of true -> lists:sublist(Tokens, length(Tokens) - 1);
                              false -> Tokens end,
    Verbo = lists:last(AntesCierre),
    PrefijoVerbo = lists:sublist(AntesCierre, length(AntesCierre) - 1),
    SujetoPresente = lists:any(fun(T) -> categoria(kethari, T, "pronombre") orelse
                                        categoria(kethari, T, "sustantivo") end,
                               PrefijoVerbo) orelse
        (maps:get(rol_interrogativo, IR) =:= sujeto andalso
         maps:get(interrogativo, IR) =:= "quien" andalso
         hd(Tokens) =:= "sem"),
    case Q =:= Ka andalso SujetoPresente andalso
         verbo_conocido(kethari, Verbo) of
        true -> {ok, valida};
        false -> {error, estructura_kethari_invalida}
    end;
validar_estructura(ozh, Tokens, IR) ->
    SinTiempo = case Tokens of ["ʔoka" | R] -> R; ["venu" | R] -> R; _ -> Tokens end,
    Q = maps:get(tipo, IR) =:= pregunta,
    PosVerb = case SinTiempo of ["ne", _ | _] -> 2; _ -> 1 end,
    Verbo = lists:nth(PosVerb, SinTiempo),
    PosParticula = PosVerb + 1,
    TieneParticula = length(SinTiempo) >= PosParticula andalso
                     lists:nth(PosParticula, SinTiempo) =:= "tho",
    PosSujeto = PosParticula + 1,
    PosInicioNominal = case length(SinTiempo) >= PosSujeto andalso
                            numero_conocido(ozh, lists:nth(PosSujeto, SinTiempo)) of
        true -> PosSujeto + 1;
        false -> PosSujeto
    end,
    TieneSujeto = length(SinTiempo) >= PosInicioNominal andalso
                   (categoria(ozh, lists:nth(PosInicioNominal, SinTiempo), "pronombre") orelse
                    categoria(ozh, lists:nth(PosInicioNominal, SinTiempo), "sustantivo")),
    TienePrefijoPregunta = lists:prefix("ʔa", Verbo),
    InterrogativoCorrecto = case maps:get(interrogativo, IR) of
        undefined -> true;
        P -> palabra_interrogativa_ozh(P) =:= lists:last(Tokens)
    end,
    case TieneParticula andalso TieneSujeto andalso InterrogativoCorrecto andalso
         (Q =:= TienePrefijoPregunta) andalso
         verbo_conocido(ozh, Verbo) of
        true -> {ok, valida};
        false -> {error, estructura_ozh_invalida}
    end;
validar_estructura(Lengua, _Tokens, _IR) -> {error, {lengua_no_valida, Lengua}}.

categoria(Lengua, Token, Categoria) ->
    case axi_lexico:buscar_alien(Lengua, Token) of
        {ok, [_ | _] = Filas} ->
            lists:any(fun(D) -> maps:get(categoria, D) =:= Categoria end, Filas);
        {ok, []} -> categoria_plural(Lengua, Token, Categoria);
        _ -> categoria_plural(Lengua, Token, Categoria)
    end.

categoria_plural(kethari, Token, "sustantivo") ->
    case lists:suffix("esh", Token) andalso length(Token) > 3 of
        true -> categoria(kethari, lists:sublist(Token, length(Token) - 3),
                          "sustantivo");
        false -> false
    end;
categoria_plural(_, _, _) -> false.

palabra_interrogativa_ozh(P) ->
    case axi_lexico:buscar_es(P) of
        {ok, D} -> maps:get(ozh, D);
        _ -> ""
    end.
