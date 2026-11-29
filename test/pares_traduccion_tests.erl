%% ============================================================
%% pares_traduccion_tests: los 30 pares de prueba del equipo.
%%
%% Cada línea de test/pares_traduccion.txt dice qué debe pasar con una
%% frase: si se aprueba, si falta una lengua o si se rechaza, qué texto
%% debe salir en Kethari y en Ozh, y qué motivo debe explicar el sistema
%% cuando no traduce. Reparto: 10 afirmativas, 5 negativas, 15 preguntas.
%% ============================================================
-module(pares_traduccion_tests).
-include_lib("eunit/include/eunit.hrl").

%% Ejecuta los 30 casos sobre una base con el manual y las señales.
pares_test_() ->
    {setup, fun prueba_util:base_con_senales/0, fun prueba_util:terminar/1,
     fun(_) -> [{Frase, fun() -> probar(Caso) end} || Caso = {_, Frase, _, _, _, _, _} <- pares()] end}.

%% El archivo mantiene el reparto 10/5/15 y mezcla casos que se traducen
%% con casos que no.
reparto_test() ->
    Casos = pares(),
    Tipos = [T || {T, _, _, _, _, _, _} <- Casos],
    Resultados = [R || {_, _, R, _, _, _, _} <- Casos],
    ?assertEqual(30, length(Casos)),
    ?assertEqual(10, length([x || "afirmativa" <- Tipos])),
    ?assertEqual(5, length([x || "negativa" <- Tipos])),
    ?assertEqual(15, length([x || "pregunta" <- Tipos])),
    ?assert(lists:member("aprobada", Resultados)),
    ?assert(lists:member("no_aprobada", Resultados)),
    ?assert(lists:member("rechazada", Resultados)).

%% Traduce la frase y compara resultado, textos y motivo.
probar({_Tipo, Frase, Resultado, Kethari, Ozh, Motivo, _Demuestra}) ->
    {ok, R} = traductor:traducir(Frase),
    ?assertEqual({Frase, list_to_atom(Resultado)}, {Frase, maps:get(estado, R)}),
    ?assertEqual({Frase, kethari, Kethari}, {Frase, kethari, texto(maps:get(kethari, R))}),
    ?assertEqual({Frase, ozh, Ozh}, {Frase, ozh, texto(maps:get(ozh, R))}),
    case Motivo of
        "-" -> ?assertNot(maps:is_key(explicacion, R));
        _ -> ?assertNotEqual({Frase, nomatch},
                             {Frase, string:find(maps:get(explicacion, R), Motivo)})
    end.

%% Texto de una lengua, o "-" si no hubo traducción.
texto(#{estado := aprobada, texto := T}) -> T;
texto(_) -> "-".

%% Lee los casos del archivo.
pares() ->
    [list_to_tuple(Campos) || Campos <- axi_semillas:lineas("test/pares_traduccion.txt")].
