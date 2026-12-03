-module(morfologia_senales_tests).
-include_lib("eunit/include/eunit.hrl").

vimos_pasado_test() ->
    ?assertEqual({ok, #{raiz => "ver", persona => primera,
                        numero => plural, tiempo => pasado}},
                 morfologia:analizar("vimos")).

llegaron_pasado_test() ->
    ?assertEqual({ok, #{raiz => "llegar", persona => tercera,
                        numero => plural, tiempo => pasado}},
                 morfologia:analizar("llegaron")).

vendran_futuro_test() ->
    ?assertEqual({ok, #{raiz => "venir", persona => tercera,
                        numero => plural, tiempo => futuro}},
                 morfologia:analizar("vendran")).

esperaremos_futuro_test() ->
    ?assertEqual({ok, #{raiz => "esperar", persona => primera,
                        numero => plural, tiempo => futuro}},
                 morfologia:analizar("esperaremos")).

quieren_presente_test() ->
    ?assertEqual({ok, #{raiz => "querer", persona => tercera,
                        numero => plural, tiempo => presente}},
                 morfologia:analizar("quieren")).
