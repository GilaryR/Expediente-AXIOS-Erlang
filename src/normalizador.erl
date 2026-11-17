-module(normalizador).


-export([normalizar/1, normalizar/2, convertir_numeros/1, convertir_numeros/2]).

% Normaliza un texto utilizando el archivo de números predeterminado.
% El archivo contiene las palabras numéricas y su equivalencia en cifras.
normalizar(Texto) ->
    normalizar(Texto, "data/numeros_es.txt").

% Recibe el texto y la ubicación del archivo de números.
normalizar(Texto, ArchivoNumeros) when is_list(Texto) ->
    % Convierte todas las letras a minúsculas.
    Minusculas = string:lowercase(Texto),

    % Elimina las tildes para unificar la escritura de las palabras.
    SinTildes = quitar_tildes(Minusculas),

    % Elimina los signos de apertura y reemplaza los demás signos
    % por espacios para separar correctamente las palabras.
    Limpio = limpiar_signos(SinTildes),

    % Convierte los números escritos con palabras a cifras.
    convertir_numeros(Limpio, ArchivoNumeros).

% Permite convertir números utilizando el archivo predeterminado.
convertir_numeros(Texto) ->
    convertir_numeros(Texto, "data/numeros_es.txt").

% Convierte las palabras numéricas que aparecen en el texto.
convertir_numeros(Texto, ArchivoNumeros) ->
    % Primero intenta cargar las equivalencias del archivo externo.
    case cargar_numeros(ArchivoNumeros) of
        {ok, Numeros} ->
            % Divide el texto en palabras usando los espacios.
            Palabras = string:tokens(Texto, " \t\n\r"),

            % Recorre las palabras y convierte las que representan números.
            Resultado = convertir_lista(Palabras, Numeros, []),

            % Invierte el resultado y une nuevamente las palabras
            % para construir el texto normalizado.
            string:join(lists:reverse(Resultado), " ");

        % Si no se puede leer el archivo, devuelve el texto original.
        {error, _} ->
            Texto
    end.

% Lee el archivo que contiene las palabras numéricas.
cargar_numeros(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Binario} ->
            % Convierte el contenido del archivo a una lista de caracteres.
            Texto = unicode:characters_to_list(Binario),

            % Separa el contenido en líneas.
            Lineas = string:split(Texto, "\n", all),

            % Procesa las líneas que no están vacías ni son comentarios.
            Pares = [leer_numero(string:trim(L)) || L <- Lineas,
                     string:trim(L) =/= "",
                     hd(string:trim(L)) =/= $#],

            % Crea un mapa con cada palabra y su valor correspondiente.
            {ok, maps:from_list([P || P <- Pares, P =/= error])};

        % Devuelve el error si no se puede abrir o leer el archivo.
        Error ->
            Error
    end.

% Interpreta una línea del archivo de números.
% El formato esperado es palabra=valor.
leer_numero(Line) ->
    case string:split(Line, "=", all) of
        [Palabra, ValorTxt] ->
            % Elimina espacios innecesarios del valor.
            Valor = string:trim(ValorTxt),

            % Comprueba si el valor es un número o una palabra especial.
            Dato = case Valor of
                "escala_mil" -> escala_mil;
                "conjuncion" -> conjuncion;
                _ ->
                    % Intenta convertir el valor a un número entero.
                    try list_to_integer(Valor)
                    catch _:_ -> error
                    end
            end,

            % Si el valor no es válido, descarta la línea.
            % De lo contrario, devuelve la palabra y su equivalencia.
            case Dato of
                error -> error;
                _ -> {string:trim(Palabra), Dato}
            end;

        % Si la línea no tiene el formato esperado, se descarta.
        _ -> error
    end.

% Caso base: cuando no quedan palabras, termina el recorrido.
convertir_lista([], _Numeros, Acumulado) ->
    Acumulado;

% Procesa cada palabra del texto.
convertir_lista([Palabra | Resto], Numeros, Acumulado) ->
    % Busca la palabra en el mapa de números.
    case maps:find(Palabra, Numeros) of
        % Si es un número o la escala de mil, intenta formar
        % un número completo con las palabras siguientes.
        {ok, Valor} when is_integer(Valor); Valor =:= escala_mil ->
            {Grupo, Pendientes} = tomar_numero([Palabra | Resto], Numeros, []),

            % Calcula el valor numérico del grupo encontrado.
            case calcular_numero(Grupo, Numeros) of
                % Solo acepta resultados entre 0 y 9999.
                {ok, Numero} when Numero >= 0, Numero =< 9999 ->
                    % Reemplaza las palabras por su equivalente en cifras.
                    convertir_lista(Pendientes, Numeros,
                                    [integer_to_list(Numero) | Acumulado]);

                % Si el grupo no forma un número válido,
                % conserva la palabra y continúa.
                _ ->
                    convertir_lista(Resto, Numeros, [Palabra | Acumulado])
            end;

        % Si la palabra no es numérica, se conserva sin cambios.
        _ ->
            convertir_lista(Resto, Numeros, [Palabra | Acumulado])
    end.

% Caso base: no quedan palabras para revisar.
tomar_numero([], _Numeros, Acumulado) ->
    {lists:reverse(Acumulado), []};

% Examina las palabras consecutivas para formar un grupo numérico.
tomar_numero([Palabra | Resto] = Todo, Numeros, Acumulado) ->
    case maps:find(Palabra, Numeros) of

        % La conjunción "y" se acepta cuando ya existe
        % una parte numérica y después viene otro número.
        {ok, conjuncion} when Acumulado =/= [] ->
            case Resto of
                [Siguiente | Pendientes] ->
                    case maps:find(Siguiente, Numeros) of
                        {ok, Valor} when is_integer(Valor) ->
                            tomar_numero([Siguiente | Pendientes], Numeros,
                                         [Palabra | Acumulado]);
                        _ ->
                            {lists:reverse(Acumulado), Todo}
                    end;
                [] ->
                    {lists:reverse(Acumulado), Todo}
            end;

        % Si encuentra "mil", continúa formando el número.
        {ok, escala_mil} ->
            tomar_numero(Resto, Numeros, [Palabra | Acumulado]);

        % Si encuentra otra palabra numérica, la agrega al grupo.
        {ok, Valor} when is_integer(Valor) ->
            tomar_numero(Resto, Numeros, [Palabra | Acumulado]);

        % Si encuentra una palabra que no pertenece al número,
        % termina el grupo y devuelve las palabras pendientes.
        _ ->
            {lists:reverse(Acumulado), Todo}
    end.

% Inicia el cálculo de un grupo numérico.
% Total y Actual comienzan en cero.
calcular_numero(Palabras, Numeros) ->
    calcular_numero(Palabras, Numeros, 0, 0).

% Caso base: suma la parte acumulada al total y devuelve el resultado.
calcular_numero([], _Numeros, Total, Actual) ->
    {ok, Total + Actual};

% Calcula el valor de cada palabra del grupo.
calcular_numero([Palabra | Resto], Numeros, Total, Actual) ->
    case maps:find(Palabra, Numeros) of

        % La conjunción "y" no modifica el valor numérico.
        {ok, conjuncion} ->
            calcular_numero(Resto, Numeros, Total, Actual);

        % Cuando encuentra "mil", multiplica por mil
        % la cantidad acumulada. Si no hay cantidad, utiliza uno.
        {ok, escala_mil} ->
            Multiplicador = case Actual of 0 -> 1; _ -> Actual end,
            calcular_numero(Resto, Numeros, Total + Multiplicador * 1000, 0);

        % Suma el valor de la palabra a la cantidad actual.
        {ok, Valor} when is_integer(Valor) ->
            calcular_numero(Resto, Numeros, Total, Actual + Valor);

        % Indica que encontró una palabra que no es numérica.
        error ->
            {error, palabra_no_numerica}
    end.

% Recorre el texto carácter por carácter para quitar las tildes.
quitar_tildes([]) -> [];

quitar_tildes([C | Resto]) ->
    [sin_tilde(C) | quitar_tildes(Resto)].

% Reemplaza cada vocal acentuada por su versión sin tilde.
sin_tilde($á) -> $a;
sin_tilde($é) -> $e;
sin_tilde($í) -> $i;
sin_tilde($ó) -> $o;
sin_tilde($ú) -> $u;
sin_tilde($ü) -> $u;

% Conserva cualquier otro carácter, incluida la ñ.
sin_tilde(C) -> C.

% Caso base: termina cuando no quedan caracteres.
limpiar_signos([]) -> [];

% Elimina los signos de apertura de interrogación y exclamación.
limpiar_signos([C | Resto]) when C =:= $¿; C =:= $¡ ->
    limpiar_signos(Resto);

% Reemplaza los signos de puntuación por espacios.
limpiar_signos([C | Resto])
  when C =:= $?; C =:= $!; C =:= $.; C =:= $,;
       C =:= $;; C =:= $: ->
    [$  | limpiar_signos(Resto)];

% Si el carácter no es un signo que deba modificarse,
% lo conserva y continúa recorriendo el texto.
limpiar_signos([C | Resto]) ->
    [C | limpiar_signos(Resto)].