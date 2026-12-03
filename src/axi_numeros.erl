-module(axi_numeros).
-export([generar/2, leer/2, es_numero/2]).

%% Números en Kethari y Ozh (Manual v0.7, sección 3.2).
%% "Las cantidades de más de una cifra se forman encadenando cifras
%% con guiones". Las cifras salen de la tabla guardada en la base.
%% Decisión del profesor: se usa SOLO la tabla. Como Kethari no tiene
%% 6, 7, 8 ni 9, una cantidad con esas cifras no se puede escribir en
%% Kethari y el sistema lo explica en vez de inventar.

% Sin número no se genera nada.
generar(_Lengua, undefined) -> {ok, []};
generar(_Lengua, ninguno) -> {ok, []};

% Cantidades de 0 a 9999.
generar(Lengua, N) when is_integer(N), N >= 0, N =< 9999 ->
    Cifras = [list_to_integer([D]) || D <- integer_to_list(N)],
    Palabras = [cifra(Lengua, C) || C <- Cifras],
    case [C || {C, ""} <- lists:zip(Cifras, Palabras)] of
        [] -> {ok, [string:join(Palabras, separador(Lengua))]};
        Faltan -> {error, {cifra_sin_palabra, Lengua, N, lists:usort(Faltan)}}
    end;

generar(Lengua, N) ->
    {error, {numero_fuera_de_rango, Lengua, N}}.

% Palabra de una cifra en la tabla ("" si la tabla no la tiene).
cifra(Lengua, Valor) ->
    case [maps:get(Lengua, F) || F = #{valor := V} <- axi_lexico:numeros_alien(),
                                 V =:= Valor] of
        [P | _] -> P;
        [] -> ""
    end.

separador(Lengua) -> axi_lexico:regla(Lengua, separador_numero).

% Lee un número alienígena: "ois-ulo" -> {ok, 15}. Si alguna parte no
% es una cifra de la tabla, devuelve error.
leer(Lengua, Texto) ->
    Partes = string:split(Texto, separador(Lengua), all),
    Tabla = [{maps:get(Lengua, F), V} || F = #{valor := V} <- axi_lexico:numeros_alien(),
                                        maps:get(Lengua, F) =/= ""],
    Valores = [proplists:get_value(P, Tabla) || P <- Partes],
    case lists:member(undefined, Valores) of
        true -> error;
        false -> {ok, list_to_integer(lists:flatten([integer_to_list(V) || V <- Valores]))}
    end.

es_numero(Lengua, Texto) ->
    leer(Lengua, Texto) =/= error.
