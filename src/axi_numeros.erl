-module(axi_numeros).
-export([generar/2]).

% --------------------------------------------------
% FUNCIÓN PRINCIPAL: GENERACIÓN DE NÚMEROS
% --------------------------------------------------

% Si no se recibe ningún número, devuelve una lista vacía.
generar(_Lengua, undefined) -> {ok, []};

% Acepta números enteros entre 0 y 9999.
generar(Lengua, N) when is_integer(N), N >= 0, N =< 9999 ->

    % Carga el archivo que contiene los números en ambos idiomas.
    case cargar() of
        {ok, Mapa} ->

            % Selecciona el idioma en el que se generará el número.
            Indice = case Lengua of
                kethari -> kethari;
                ozh -> ozh
            end,

            % Busca si el número completo está registrado en el archivo.
            case maps:find(N, Mapa) of
                {ok, D} ->

                    % Obtiene la equivalencia del número en el idioma elegido.
                    Valor = maps:get(Indice, D),

                    % Comprueba que exista una traducción.
                    case Valor of
                        "" -> {error, {numero_no_documentado, Lengua, N}};
                        _ -> {ok, [Valor]}
                    end;

                % Si el número completo no existe, intenta
                % construirlo utilizando la traducción de sus dígitos.
                error -> componer(Lengua, integer_to_list(N), Mapa)
            end
    end;

% Si el número no es válido o está fuera del rango permitido,
% devuelve un error indicando el idioma y el valor recibido.
generar(Lengua, N) ->
    {error, {numero_fuera_de_rango, Lengua, N}}.

% --------------------------------------------------
% COMPOSICIÓN DE NÚMEROS
% --------------------------------------------------

componer(Lengua, Digitos, Mapa) ->

    % Selecciona la clave correspondiente al idioma solicitado.
    Indice = case Lengua of
        kethari -> kethari;
        ozh -> ozh
    end,

    % Recorre cada dígito del número y busca su traducción
    % individual dentro del mapa.
    Valores = [
        maps:get(Indice, maps:get(list_to_integer([D]), Mapa, #{}), "")
        || D <- Digitos
    ],

    % Comprueba si alguno de los dígitos no tiene traducción.
    case lists:member("", Valores) of
        true ->
            {error, {digito_no_documentado, Lengua, Digitos}};

        % Si todos los dígitos tienen traducción,
        % los une utilizando un guion como separador.
        false ->
            {ok, [string:join(Valores, "-")]}
    end.

% --------------------------------------------------
% CARGA DEL ARCHIVO DE NÚMEROS
% --------------------------------------------------

cargar() ->

    % Lee el archivo externo que contiene las equivalencias numéricas.
    case file:read_file("data/numeros_alien.txt") of
        {ok, B} ->

            % Convierte el contenido del archivo a caracteres
            % y separa cada línea utilizando el salto de línea.
            Lineas = string:split(unicode:characters_to_list(B), "\n", all),

            % Procesa las líneas que no están vacías
            % y descarta las que comienzan con el símbolo #.
            Datos = [
                leer(L)
                || L <- Lineas,
                   string:trim(L) =/= "",
                   hd(string:trim(L)) =/= $#
            ],

            % Construye un mapa con los números y sus traducciones.
            % Descarta las líneas que no pudieron interpretarse.
            {ok, maps:from_list([P || P <- Datos, P =/= error])};

        % Si ocurre un error al leer el archivo, lo devuelve.
        Error -> Error
    end.

% --------------------------------------------------
% INTERPRETACIÓN DE CADA LÍNEA DEL ARCHIVO
% --------------------------------------------------

leer(Line) ->

    % Elimina espacios innecesarios y separa los campos
    % utilizando el carácter |.
    case string:split(string:trim(Line), "|", all) of

        % Espera cuatro campos:
        % Número | Kethari | Ozh | Fuente.
        [V, K, O, _Fuente] ->

            % Intenta convertir el primer campo en un entero.
            try list_to_integer(V) of
                N ->

                    % Devuelve el número junto con sus equivalencias
                    % en Kethari y Ozh.
                    {N, #{kethari => K, ozh => O}}

            % Si no puede convertir el valor en número,
            % descarta esa línea.
            catch _:_ -> error
            end;

        % Si la línea no tiene el formato esperado,
        % también se descarta.
        _ -> error
    end.