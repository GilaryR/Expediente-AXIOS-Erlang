-module(senales_semana1_tests).
-include_lib("eunit/include/eunit.hrl").

salidas_del_archivo_test_() ->
    {timeout, 30, fun probar_salidas/0}.

probar_salidas() ->
    {ok, Binario} = file:read_file("data/senales_semana1.txt"),
    Texto = unicode:characters_to_list(Binario),
    Lineas = string:split(Texto, "\n", all),
    Salidas = [obtener_salida(L) || L <- Lineas,
               L =/= [], hd(L) =/= $#,
               lists:prefix("SENAL|", L)],
    ?assertEqual(15, length(Salidas)),
    {ok, Vocabulario} = corrector:cargar_vocabulario("data/vocabulario_es.txt"),
    lists:foreach(fun(Salida) ->
        Normalizada = normalizador:normalizar(Salida),
        {ok, Tokens} = lexer_es:analizar(Normalizada),
        ?assert(Tokens =/= []),
        lists:foreach(fun
            ({palabra, Palabra, _}) ->
                ?assert(lists:member(Palabra, Vocabulario)),
                ?assertEqual({correcta, Palabra},
                             corrector:corregir(Palabra, Vocabulario));
            ({numero, _Numero, _}) -> ok;
            ({signo, _Signo, _}) -> ok;
            (Otro) -> ?assertEqual(token_no_esperado, Otro)
        end, Tokens)
    end, Salidas).

obtener_salida(Line) ->
    Campos = string:split(Line, "|", all),
    string:trim(lists:nth(5, Campos)).
