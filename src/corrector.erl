-module(corrector).
-export([distancia/2, corregir/1, corregir/2, cargar_vocabulario/1]).

corregir(Palabra) ->
    case cargar_vocabulario("data/vocabulario_es.txt") of
        {ok, Vocabulario} -> corregir(Palabra, Vocabulario);
        {error, Razon} -> {error, {no_se_pudo_cargar_vocabulario, Razon}}
    end.

cargar_vocabulario(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Binario} ->
            Texto = unicode:characters_to_list(Binario),
            Lineas = string:split(Texto, "\n", all),
            Palabras = [string:lowercase(string:trim(L)) || L <- Lineas,
                        string:trim(L) =/= "",
                        hd(string:trim(L)) =/= $#],
            {ok, lists:usort(Palabras)};
        Error ->
            Error
    end.

corregir(PalabraOriginal, Vocabulario) ->
    Palabra = string:lowercase(string:trim(PalabraOriginal)),
    VocabularioLimpio =
        [string:lowercase(string:trim(P)) || P <- Vocabulario],
    case lists:member(Palabra, VocabularioLimpio) of
        true ->
            {correcta, Palabra};
        false ->
            buscar_correccion(Palabra, VocabularioLimpio)
    end.

buscar_correccion(_Palabra, []) ->
    {desconocida, _Palabra};
buscar_correccion(Palabra, Vocabulario) ->
    {Mejor, Distancia} =
        buscar_mejor(Palabra, Vocabulario, {"", 100000}),
    Limite = max(1, length(string:to_graphemes(Palabra)) div 3),
    case Distancia =< Limite of
        true -> {corregida, Mejor};
        false -> {desconocida, Palabra}
    end.

buscar_mejor(_Palabra, [], Mejor) ->
    Mejor;
buscar_mejor(Palabra, [Candidata | Resto], {MejorPalabra, MejorDistancia}) ->
    D = distancia(Palabra, Candidata),
    case D < MejorDistancia of
        true -> buscar_mejor(Palabra, Resto, {Candidata, D});
        false -> buscar_mejor(Palabra, Resto, {MejorPalabra, MejorDistancia})
    end.

distancia(A, B) ->
    ListaA = string:to_graphemes(A),
    ListaB = string:to_graphemes(B),
    FilaInicial = lists:seq(0, length(ListaB)),
    FilaFinal = calcular_filas(ListaA, ListaB, FilaInicial, 1),
    lists:last(FilaFinal).

calcular_filas([], _B, Fila, _Indice) ->
    Fila;
calcular_filas([Caracter | Resto], B, FilaAnterior, Indice) ->
    FilaNueva = calcular_columnas(B, Caracter, FilaAnterior, [Indice], 1),
    calcular_filas(Resto, B, FilaNueva, Indice + 1).

calcular_columnas([], _Caracter, _Anterior, Acumulado, _Columna) ->
    lists:reverse(Acumulado);
calcular_columnas([Otro | Resto], Caracter, Anterior, Acumulado, Columna) ->
    Insercion = hd(Acumulado) + 1,
    Eliminacion = lists:nth(Columna + 1, Anterior) + 1,
    Costo = case Caracter =:= Otro of true -> 0; false -> 1 end,
    Sustitucion = lists:nth(Columna, Anterior) + Costo,
    Valor = min(Insercion, min(Eliminacion, Sustitucion)),
    calcular_columnas(Resto, Caracter, Anterior,
                      [Valor | Acumulado], Columna + 1).
