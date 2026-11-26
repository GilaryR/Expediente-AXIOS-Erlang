-module(normalizador).

-export([normalizar/1, normalizar/2, convertir_numeros/1, convertir_numeros/2,
         cargar_numeros/1]).

% Normaliza un texto con las palabras numéricas guardadas en la base de datos.
normalizar(Texto) when is_list(Texto) ->
    Limpio = limpiar_signos(quitar_tildes(string:lowercase(Texto))),
    convertir_con_mapa(Limpio, numeros_bd()).

% Palabras numéricas del español guardadas en la base (axi_semillas).
numeros_bd() ->
    maps:from_list([{P, V} || #{palabra := P, valor := V} <- axi_db:todos(numero_es)]).

% Proceso principal de normalización:
% 1. Convierte todo el texto a minúsculas.
% 2. Elimina las tildes.
% 3. Limpia los signos de puntuación y anotaciones.
% 4. Convierte los números escritos en palabras a cifras.
normalizar(Texto, ArchivoNumeros) when is_list(Texto) ->
    Minusculas = string:lowercase(Texto),
    SinTildes = quitar_tildes(Minusculas),
    Limpio = limpiar_signos(SinTildes),
    convertir_numeros(Limpio, ArchivoNumeros).

% Convierte los números usando las palabras numéricas de la base de datos.
convertir_numeros(Texto) ->
    convertir_con_mapa(Texto, numeros_bd()).

% Lee el archivo de números y comienza el proceso de conversión.
convertir_numeros(Texto, ArchivoNumeros) ->
    case cargar_numeros(ArchivoNumeros) of
        {ok, Numeros} -> convertir_con_mapa(Texto, Numeros);
        {error, _} ->
            % Si no se puede leer el archivo, devuelve el texto original.
            Texto
    end.

% Separa el texto en palabras, convierte los números y vuelve a unirlo.
convertir_con_mapa(Texto, Numeros) ->
    TextoLimpio = quitar_tildes(string:lowercase(Texto)),
    Palabras = string:tokens(TextoLimpio, " \t\n\r"),
    Resultado = convertir_lista(Palabras, Numeros, []),
    string:join(lists:reverse(Resultado), " ").

% Lee el archivo externo que contiene las palabras y sus valores numéricos.
cargar_numeros(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Binario} ->
            % Convierte el contenido del archivo a una lista de caracteres.
            Texto = unicode:characters_to_list(Binario),

            % Separa el contenido por líneas.
            Lineas = string:split(Texto, "\n", all),

            % Ignora las líneas vacías y los comentarios que comienzan con #.
            Pares = [leer_numero(string:trim(L)) || L <- Lineas,
                     string:trim(L) =/= "",
                     hd(string:trim(L)) =/= $#],

            % Crea un mapa con cada palabra y su valor correspondiente.
            {ok, maps:from_list([P || P <- Pares, P =/= error])};
        Error ->
            % Devuelve el error si no se pudo abrir o leer el archivo.
            Error
    end.

% Interpreta una línea del archivo de números.
% El formato esperado es: palabra=valor.
leer_numero(Line) ->
    case string:split(Line, "=", all) of
        [Palabra, ValorTxt] ->
            Valor = string:trim(ValorTxt),

            % Identifica si el valor es un número o una palabra especial.
            Dato = case Valor of
                "escala_mil" -> escala_mil;
                "conjuncion" -> conjuncion;
                _ ->
                    try list_to_integer(Valor)
                    catch _:_ -> error
                    end
            end,

            % Si el valor es válido, devuelve la palabra junto con su dato.
            case Dato of
                error -> error;
                _ -> {string:trim(Palabra), Dato}
            end;
        _ -> error
    end.

% Recorre la lista de palabras y construye el resultado convertido.
convertir_lista([], _Numeros, Acumulado) ->
    Acumulado;

% Caso especial para "un".
% Evita convertirlo a 1 cuando funciona como artículo.
% Si después aparece otra palabra numérica, sí se procesa como parte del número.
convertir_lista(["un", Siguiente | Resto], Numeros, Acumulado) ->
    case maps:find(Siguiente, Numeros) of
        {ok, Valor} when is_integer(Valor); Valor =:= escala_mil ->
            convertir_numero_inicio(
                ["un", Siguiente | Resto], Numeros, Acumulado);
        _ ->
            convertir_lista([Siguiente | Resto], Numeros,
                            ["un" | Acumulado])
    end;

% Mismo tratamiento especial para "una".
convertir_lista(["una", Siguiente | Resto], Numeros, Acumulado) ->
    case maps:find(Siguiente, Numeros) of
        {ok, Valor} when is_integer(Valor); Valor =:= escala_mil ->
            convertir_numero_inicio(
                ["una", Siguiente | Resto], Numeros, Acumulado);
        _ ->
            convertir_lista([Siguiente | Resto], Numeros,
                            ["una" | Acumulado])
    end;

% Para las demás palabras, intenta identificar si comienza un número.
convertir_lista([Palabra | Resto], Numeros, Acumulado) ->
    convertir_numero_inicio([Palabra | Resto], Numeros, Acumulado).

% Comprueba si la palabra actual pertenece al archivo de números.
convertir_numero_inicio([Palabra | Resto], Numeros, Acumulado) ->
    case maps:find(Palabra, Numeros) of
        {ok, Valor} when is_integer(Valor); Valor =:= escala_mil ->

            % Agrupa todas las palabras que forman un mismo número.
            {Grupo, Pendientes} =
                tomar_numero([Palabra | Resto], Numeros, []),

            % Calcula el valor numérico del grupo encontrado.
            case calcular_numero(Grupo, Numeros) of
                {ok, Numero} when Numero >= 0, Numero =< 9999 ->

                    % Agrega el número convertido al resultado.
                    convertir_lista(Pendientes, Numeros,
                                    [integer_to_list(Numero) | Acumulado]);
                _ ->
                    % Si el grupo no es válido, conserva la palabra original.
                    convertir_lista(Resto, Numeros,
                                    [Palabra | Acumulado])
            end;
        _ ->
            % Si no es un número, conserva la palabra sin modificar.
            convertir_lista(Resto, Numeros, [Palabra | Acumulado])
    end.

% Reúne las palabras consecutivas que pertenecen a un número.
% El acumulado guarda las palabras encontradas en orden inverso.
tomar_numero([], _Numeros, Acumulado) ->
    {lists:reverse(Acumulado), []};

tomar_numero([Palabra | Resto] = Todo, Numeros, Acumulado) ->
    case maps:find(Palabra, Numeros) of

        % Permite continuar después de una conjunción como "y",
        % siempre que ya exista una parte numérica y después venga otro número.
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

        % Si encuentra la escala de mil, la agrega al grupo.
        {ok, escala_mil} ->
            tomar_numero(Resto, Numeros, [Palabra | Acumulado]);

        % Si encuentra otro valor numérico, también lo agrega.
        {ok, Valor} when is_integer(Valor) ->
            tomar_numero(Resto, Numeros, [Palabra | Acumulado]);

        % Si la palabra no pertenece a un número, termina el grupo.
        _ ->
            {lists:reverse(Acumulado), Todo}
    end.

% Inicia el cálculo de un número.
% Total guarda las cantidades acumuladas y Actual guarda el grupo actual.
calcular_numero(Palabras, Numeros) ->
    calcular_numero(Palabras, Numeros, 0, 0).

% Cuando ya no quedan palabras, suma el total y el grupo actual.
calcular_numero([], _Numeros, Total, Actual) ->
    {ok, Total + Actual};

% Procesa cada palabra del grupo numérico.
calcular_numero([Palabra | Resto], Numeros, Total, Actual) ->
    case maps:find(Palabra, Numeros) of

        % La conjunción "y" no modifica el valor numérico.
        {ok, conjuncion} ->
            calcular_numero(Resto, Numeros, Total, Actual);

        % Al encontrar mil, multiplica el grupo actual por 1000.
        {ok, escala_mil} ->
            Multiplicador = case Actual of 0 -> 1; _ -> Actual end,
            calcular_numero(Resto, Numeros,
                            Total + Multiplicador * 1000, 0);

        % Suma el valor de la palabra al grupo actual.
        {ok, Valor} when is_integer(Valor) ->
            calcular_numero(Resto, Numeros, Total, Actual + Valor);

        % Indica que se encontró una palabra que no es numérica.
        error ->
            {error, palabra_no_numerica}
    end.

% Recorre el texto para quitar las tildes.
quitar_tildes([]) -> [];
quitar_tildes([C | Resto]) ->
    [sin_tilde(C) | quitar_tildes(Resto)].

% Reemplaza cada vocal con tilde por su equivalente sin tilde.
sin_tilde($á) -> $a;
sin_tilde($é) -> $e;
sin_tilde($í) -> $i;
sin_tilde($ó) -> $o;
sin_tilde($ú) -> $u;
sin_tilde($ü) -> $u;
sin_tilde(C) -> C.

% Limpia los signos del texto.
limpiar_signos([]) -> [];

% Cuando encuentra [, elimina la anotación que viene después.
% Deja un espacio para separar correctamente las palabras.
limpiar_signos([$[ | Resto]) ->
    [$  | quitar_anotacion(Resto)];

% Elimina los signos de apertura de pregunta y exclamación.
limpiar_signos([C | Resto]) when C =:= $¿; C =:= $¡ ->
    limpiar_signos(Resto);

% Reemplaza los signos de puntuación por espacios.
limpiar_signos([C | Resto])
  when C =:= $?; C =:= $!; C =:= $.; C =:= $,;
       C =:= $;; C =:= $: ->
    [$  | limpiar_signos(Resto)];

% Conserva los demás caracteres.
limpiar_signos([C | Resto]) ->
    [C | limpiar_signos(Resto)].

% Elimina el contenido de una anotación hasta encontrar ].
quitar_anotacion([]) -> [];
quitar_anotacion([$] | Resto]) ->
    limpiar_signos(Resto);
quitar_anotacion([_ | Resto]) ->
    quitar_anotacion(Resto).
