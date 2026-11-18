-module(corrector).
-export([distancia/2, corregir/1, corregir/2, cargar_vocabulario/1]).

% Inicia con la corrección de una palabra utilizando el vocabulario establecido.
corregir(Palabra) ->
    case cargar_vocabulario("data/vocabulario_es.txt") of
        {ok, Vocabulario} -> corregir(Palabra, Vocabulario);
        {error, Razon} -> {error, {no_se_pudo_cargar_vocabulario, Razon}}
    end.

% Lee el archivo que contiene el vocabulario en español que se estableció.
cargar_vocabulario(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Binario} ->
            % Convierte el vocabulario del archivo en una lista de caracteres.
            Texto = unicode:characters_to_list(Binario),

            % Separa el vocabulario del archivo por líneas.
            Lineas = string:split(Texto, "\n", all),

            % Elimina las líneas vacías y los comentarios. Además convierte las palabras a minúsculas.
            Palabras = [string:lowercase(string:trim(L)) || L <- Lineas,
                        string:trim(L) =/= "",
                        hd(string:trim(L)) =/= $#],
            
            % Elimina las palabras duplicadas y ordena el vocabulario.
            {ok, lists:usort(Palabras)};
        Error ->
            % Devuelve error si no se puede leer el archivo.
            Error
    end.

% Comprueba si una palabra existe en el vocabulario definido.
corregir(PalabraOriginal, Vocabulario) ->
    % Normaliza la palabra y el vocabulario en minúsculas.
    Palabra = string:lowercase(string:trim(PalabraOriginal)),
    VocabularioLimpio =
        [string:lowercase(string:trim(P)) || P <- Vocabulario],
    
    % Verifica si la palabra se encuentra en el vocabulario.
    case lists:member(Palabra, VocabularioLimpio) of
        true ->
            {correcta, Palabra};
        false ->
            buscar_correccion(Palabra, VocabularioLimpio)
    end.

% Da a conocer que la palabra es desconocida cuando el vocabulario está vacío.
buscar_correccion(_Palabra, []) ->
    {desconocida, _Palabra};

% Busca la palabra del vocabulario que más se parece a la original.
buscar_correccion(Palabra, Vocabulario) ->
    {Mejor, Distancia} =
        buscar_mejor(Palabra, Vocabulario, {"", 100000}),
    
    % Establece la distancia máxima permitida para aceptar una corrección.
    Limite = max(1, length(string:to_graphemes(Palabra)) div 3),
    
    % Comprueba si la mejor coincidencia cumple con el límite establecido.
    case Distancia =< Limite of
        true -> {corregida, Mejor};
        false -> {desconocida, Palabra}
    end.

% Devuelve la mejor coincidencia cuando termina de recorrer el vocabulario.
buscar_mejor(_Palabra, [], Mejor) ->
    Mejor;

% Compara la palabra original con cada candidata del vocabulario.
buscar_mejor(Palabra, [Candidata | Resto], {MejorPalabra, MejorDistancia}) ->
    D = distancia(Palabra, Candidata),
    case D < MejorDistancia of
        true -> buscar_mejor(Palabra, Resto, {Candidata, D});
        false -> buscar_mejor(Palabra, Resto, {MejorPalabra, MejorDistancia})
    end.

% Calcula la distancia de Levenshtein entre dos palabras.
distancia(A, B) ->
    % Convierte ambas palabras en listas de caracteres.
    ListaA = string:to_graphemes(A),
    ListaB = string:to_graphemes(B),

    % Inicializa la primera fila de la matriz de comparación.
    FilaInicial = lists:seq(0, length(ListaB)),

    % Calcula las filas necesarias para obtener la distancia.
    FilaFinal = calcular_filas(ListaA, ListaB, FilaInicial, 1),
    lists:last(FilaFinal).

% Finaliza el cálculo cuando no quedan caracteres por comparar.
calcular_filas([], _B, Fila, _Indice) ->
    Fila;

% Calcula una nueva fila por cada carácter de la primera palabra.
calcular_filas([Caracter | Resto], B, FilaAnterior, Indice) ->
    FilaNueva = calcular_columnas(B, Caracter, FilaAnterior, [Indice], 1),
    calcular_filas(Resto, B, FilaNueva, Indice + 1).

% Finaliza el cálculo cuando no quedan caracteres en la segunda palabra.
calcular_columnas([], _Caracter, _Anterior, Acumulado, _Columna) ->
    lists:reverse(Acumulado);

% Calcula los costos de inserción, eliminación y sustitución.
calcular_columnas([Otro | Resto], Caracter, Anterior, Acumulado, Columna) ->
    Insercion = hd(Acumulado) + 1,
    Eliminacion = lists:nth(Columna + 1, Anterior) + 1,

    % Asigna un costo de cero si los caracteres son iguales.
    Costo = case Caracter =:= Otro of true -> 0; false -> 1 end,
    Sustitucion = lists:nth(Columna, Anterior) + Costo,
    
    % Selecciona el menor costo de las tres operaciones.
    Valor = min(Insercion, min(Eliminacion, Sustitucion)),
    calcular_columnas(Resto, Caracter, Anterior,
                      [Valor | Acumulado], Columna + 1).
