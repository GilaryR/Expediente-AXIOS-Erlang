%% ============================================================
%% pares_traduccion_tests: pruebas de integración extremo a extremo.
%%
%% Evalúa los 30 casos de test/pares_traduccion.txt (10 afirmativas,
%% 5 negativas y 15 preguntas) verificando que todas salgan aprobadas
%% y coincidan con las traducciones esperadas en Kethari y Ozh.
%% ============================================================
-module(pares_traduccion_tests).
-include_lib("eunit/include/eunit.hrl").

%% Ejecuta los 30 casos sobre una base cargada con el manual y las señales.
pares_test_() ->
    {setup, fun prueba_util:base_con_senales/0, fun prueba_util:terminar/1,
     fun(_) -> [{Frase, fun() -> probar(Frase, K, O) end} || {_, Frase, K, O} <- pares()] end}.

%% Verifica que el archivo mantenga exactamente la distribución 10/5/15.
reparto_test() ->
    Tipos = [T || {T, _, _, _} <- pares()],
    ?assertEqual(30, length(Tipos)),
    ?assertEqual(10, length([x || "afirmativa" <- Tipos])),
    ?assertEqual(5, length([x || "negativa" <- Tipos])),
    ?assertEqual(15, length([x || "pregunta" <- Tipos])).

%% Traduce una frase y comprueba aprobación y equivalencia exacta en ambas lenguas.
probar(Frase, KethariEsperado, OzhEsperado) ->
    {ok, R} = traductor:traducir(Frase),
    ?assertEqual({Frase, aprobada}, {Frase, maps:get(estado, R)}),
    ?assertEqual(KethariEsperado, maps:get(texto, maps:get(kethari, R))),
    ?assertEqual(OzhEsperado, maps:get(texto, maps:get(ozh, R))).

%% Carga y parsea las líneas del archivo de casos de prueba.
pares() ->
    [list_to_tuple(Campos) || Campos <- axi_semillas:lineas("test/pares_traduccion.txt")].