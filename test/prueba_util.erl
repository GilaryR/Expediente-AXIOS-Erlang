%% Funciones comunes de las pruebas: usan una base de datos aparte
%% (data/axios_test.dets) para no tocar la base real.
-module(prueba_util).
-export([base_limpia/0, base_con_senales/0, terminar/1]).

%% Base recién creada desde el manual v0.7.
base_limpia() ->
    ok = axi_db:usar("data/axios_test.dets"),
    ok = axi_db:reiniciar().

%% Base con el manual y las señales de las semanas 1 y 2 (con la corrección).
base_con_senales() ->
    base_limpia(),
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana1.txt"),
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    ok.

terminar(_) -> axi_db:cerrar().
