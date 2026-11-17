-module(lexer_es).
-export([analizar/1]).

% Analizador léxico construido manualmente.
% Las posiciones comienzan en 1 y cuentan caracteres Unicode.
analizar(Texto) when is_list(Texto) ->
    % Inicia el recorrido desde la posición 1
    % y con una lista vacía para almacenar los tokens.
    analizar_caracteres(Texto, 1, []).

% Caso base: cuando ya no quedan caracteres,
% devuelve todos los tokens encontrados en el orden original.
analizar_caracteres([], _Posicion, Acumulado) ->
    {ok, lists:reverse(Acumulado)};

% Identifica los espacios, tabulaciones y saltos de línea.
% Los consume, pero no genera tokens para ellos.
analizar_caracteres([C | Resto], Posicion, Acumulado)
  when C =:= $ ; C =:= $\t; C =:= $\n; C =:= $\r ->
    % Avanza una posición y continúa con el siguiente carácter.
    analizar_caracteres(Resto, Posicion + 1, Acumulado);

% Identifica los signos de puntuación e interrogación
% y exclamación.
analizar_caracteres([C | Resto], Posicion, Acumulado)
  when C =:= $?; C =:= $!; C =:= $.; C =:= $,;
       C =:= $;; C =:= $:; C =:= $¿; C =:= $¡ ->

    % Crea un token de tipo signo.
    Token = {signo, [C], Posicion},

    % Avanza una posición porque el signo ocupa un carácter.
    analizar_caracteres(Resto, Posicion + 1, [Token | Acumulado]);

% Comprueba si el carácter actual es un dígito.
analizar_caracteres([C | Resto], Posicion, Acumulado)
  when C >= $0, C =< $9 ->

    % Reúne todos los dígitos consecutivos.
    {Lexema, Pendientes} = tomar_mientras([C | Resto], fun es_digito/1, []),

    % Crea el token de tipo número con su posición inicial.
    Token = {numero, Lexema, Posicion},

    % Avanza tantas posiciones como caracteres tenga el número.
    analizar_caracteres(Pendientes, Posicion + length(Lexema),
                        [Token | Acumulado]);

% Si no es espacio, signo ni número, comprueba si es una letra.
analizar_caracteres([C | Resto], Posicion, Acumulado) ->
    case es_letra(C) of
        true ->
            % Reúne todas las letras consecutivas para formar una palabra.
            {Lexema, Pendientes} =
                tomar_mientras([C | Resto], fun es_letra/1, []),

            % Crea el token de tipo palabra.
            Token = {palabra, Lexema, Posicion},

            % Avanza según la cantidad de caracteres de la palabra.
            analizar_caracteres(Pendientes, Posicion + length(Lexema),
                                [Token | Acumulado]);

        false ->
            % Si el carácter no pertenece a ningún grupo reconocido,
            % lo clasifica como desconocido.
            Token = {desconocido, [C], Posicion},

            % Avanza una posición y continúa el análisis.
            analizar_caracteres(Resto, Posicion + 1, [Token | Acumulado])
    end.

% Caso base: termina cuando no quedan caracteres por revisar.
tomar_mientras([], _Funcion, Acumulado) ->
    {lists:reverse(Acumulado), []};

% Revisa los caracteres consecutivos que cumplen una condición.
tomar_mientras([C | Resto] = Todo, Funcion, Acumulado) ->
    case Funcion(C) of
        true ->
            % Si el carácter cumple la condición,
            % lo agrega al lexema y continúa.
            tomar_mientras(Resto, Funcion, [C | Acumulado]);

        false ->
            % Si no cumple la condición, termina el lexema
            % y devuelve los caracteres que faltan por analizar.
            {lists:reverse(Acumulado), Todo}
    end.

% Comprueba si un carácter es un dígito entre 0 y 9.
es_digito(C) ->
    C >= $0 andalso C =< $9.

% Comprueba si un carácter pertenece al alfabeto reconocido.
% Incluye letras mayúsculas, minúsculas, vocales acentuadas,
% la ü y la ñ.
es_letra(C) ->
    (C >= $a andalso C =< $z) orelse
    (C >= $A andalso C =< $Z) orelse
    lists:member(C, [$á,$é,$í,$ó,$ú,$ü,$ñ,$Á,$É,$Í,$Ó,$Ú,$Ü,$Ñ]).