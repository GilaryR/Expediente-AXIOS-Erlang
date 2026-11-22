%% Declaración del módulo de gestión y consulta del léxico multilingüe (Español, Kethari, Ozh)
-module(axi_lexico).

%% Exportación de las funciones públicas disponibles para otros módulos
-export([buscar_es/1, buscar_alien/2, filas/0, posesivo/2]).

%% -------------------------------------------------------------------
%% Lectura y parseo del archivo de diccionario
%% -------------------------------------------------------------------

%% Lee el archivo "data/lexico.txt", ignora líneas vacías o comentarios (#),
%% y devuelve {ok, ListaDeFilas} donde cada fila tiene exactamente 4 columnas separadas por '|'.
filas() ->
    case file:read_file("data/lexico.txt") of
        {ok, Bin} ->
            %% Convierte el binario a lista de caracteres UTF-8 y divide por saltos de línea
            Lineas = string:split(unicode:characters_to_list(Bin), "\n", all),
            %% Comprensión de lista para filtrar líneas válidas y dividirlas por el delimitador '|'
            {ok, [Campos || L <- Lineas,
                            string:trim(L) =/= "",             %% Ignora líneas en blanco
                            hd(string:trim(L)) =/= $#,         %% Ignora líneas comentadas con '#'
                            Campos <- [string:split(string:trim(L), "|", all)],
                            length(Campos) =:= 4]};            %% Asegura el formato de 4 columnas
        Error -> Error
    end.

%% -------------------------------------------------------------------
%% Funciones de búsqueda y validación
%% -------------------------------------------------------------------

%% Busca una palabra en español (sin distinguir mayúsculas/minúsculas) en el léxico.
%% Si la encuentra, verifica si su equivalente en Kethari sigue vigente antes de devolverla.
buscar_es(Palabra) ->
    case filas() of
        {ok, Filas} ->
            %% Filtra coincidencia en la primera columna (español) y convierte a mapa
            case [fila_a_mapa(F) || F <- Filas,
                  string:lowercase(lists:nth(1, F)) =:= string:lowercase(Palabra)] of
                [Dato | _] -> validar_vigencia(Palabra, Dato);
                [] -> {error, palabra_no_registrada}
            end;
        Error -> Error
    end.

%% Consulta en axi_db si el término Kethari asociado tiene un significado actualizado vigente.
%% Si existe una actualización y no coincide con el término buscado, retorna un error informativo.
validar_vigencia(Termino, Dato) ->
    case axi_db:buscar_palabra(maps:get(kethari, Dato)) of
        {ok, Actualizaciones} ->
            %% Extrae registros de tipo 'significado_vigente' para la lengua "kethari"
            case [Nuevo || {significado_vigente, "kethari", _Palabra,
                            Nuevo, _Fecha} <- Actualizaciones] of
                [Nuevo | _] ->
                    case string:lowercase(Termino) =:= string:lowercase(Nuevo) of
                        true -> {ok, Dato};
                        false -> {error, {significado_kethari_actualizado,
                                          maps:get(es, Dato), Nuevo}}
                    end;
                [] -> {ok, Dato}
            end;
        %% Si no hay registro o falla la consulta en BD, asume el dato del archivo como válido
        _ -> {ok, Dato}
    end.

%% Busca una palabra en una lengua alienígena específica ("kethari" u "ozh")
%% y devuelve todas las entradas coincidentes en formato de mapa.
buscar_alien(Lengua, Palabra) ->
    case normalizar_lengua(Lengua) of
        {ok, Indice} ->
            case filas() of
                {ok, Filas} ->
                    %% Busca en la columna correspondiente al índice de la lengua (2 o 3)
                    Encontradas = [fila_a_mapa(F) || F <- Filas,
                                   string:lowercase(lists:nth(Indice, F)) =:=
                                       string:lowercase(Palabra)],
                    {ok, Encontradas};
                Error -> Error
            end;
        Error -> Error
    end.

%% -------------------------------------------------------------------
%% Funciones auxiliares y mapeo gramatical
%% -------------------------------------------------------------------

%% Mapea el nombre de la lengua alienígena (átomo o cadena) al índice de su columna en el archivo
normalizar_lengua(kethari) -> {ok, 2};
normalizar_lengua(ozh) -> {ok, 3};
normalizar_lengua("kethari") -> {ok, 2};
normalizar_lengua("ozh") -> {ok, 3};
normalizar_lengua(Otra) -> {error, {lengua_no_valida, Otra}}.

fila_a_mapa([E, K, O, C]) ->
    #{es => E, kethari => K, ozh => O, categoria => C}.

posesivo("nuestro", _Numero) -> "anul";
posesivo("nuestra", _Numero) -> "anul";
posesivo("nuestros", _Numero) -> "anul";
posesivo("nuestras", _Numero) -> "anul";
posesivo("mi", _Numero) -> "an";
posesivo("mis", _Numero) -> "an";
posesivo("tu", _Numero) -> "ul";
posesivo("tus", _Numero) -> "ul";
posesivo("su", _Numero) -> "ir";
posesivo("sus", _Numero) -> "ir";
posesivo(_, _) -> undefined.