%% ============================================================
%% todas_las_pruebas: ejecutor general de la suite EUnit.
%%
%% Uso (desde la carpeta del proyecto):
%%   erl -noshell -pa ebin -eval "todas_las_pruebas:ejecutar()" -s init stop
%% ============================================================
-module(todas_las_pruebas).
-export([ejecutar/0]).

%% Prepara una base temporal, corre todos los módulos de prueba y borra el archivo al finalizar.
ejecutar() ->
    ok = axi_db:usar("data/axios_test.dets"),
    ok = axi_db:reiniciar(),
    Modulos = [normalizador_tests, lexer_tests, corrector_tests, morfologia_tests,
               morfologia_senales_tests, procesador_senales_tests,
               senales_semana1_tests, semana2_tests, parser_tests,
               validador_tests, pares_traduccion_tests],
    Resultado = eunit:test(Modulos, []),
    axi_db:cerrar(),
    _ = file:delete("data/axios_test.dets"),
    Resultado.