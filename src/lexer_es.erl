-module(lexer_es).
-export([analizar/1]).

%% Analizador léxico implementado manualmente mediante un AFD.
%% Las posiciones indican el carácter donde comienza cada token,
%% contando desde 1 y teniendo en cuenta los caracteres Unicode.

%% Función principal: recibe un texto y comienza el análisis
%% desde la posición 1, con una lista de tokens inicialmente vacía.
analizar(Texto) when is_list(Texto) ->
    analizar_caracteres(Texto, 1, []).


%% Cuando ya no quedan caracteres, termina el análisis.
%% Se invierte la lista porque los tokens se fueron agregando al inicio.
analizar_caracteres([], _Posicion, Acumulado) ->
    {ok, lists:reverse(Acumulado)};


%% Si encuentra un espacio, tabulación o salto de línea,
%% lo ignora y continúa con el siguiente carácter.
analizar_caracteres([C | Resto], Posicion, Acumulado)
  when C =:= $ ; C =:= $\t; C =:= $\n; C =:= $\r ->
    analizar_caracteres(Resto, Posicion + 1, Acumulado);


%% Si encuentra un signo de puntuación, lo guarda como un token
%% de tipo signo, junto con su posición en el texto.
analizar_caracteres([C | Resto], Posicion, Acumulado)
  when C =:= $?; C =:= $!; C =:= $.; C =:= $,;
       C =:= $;; C =:= $:; C =:= $¿; C =:= $¡ ->
    Token = {signo, [C], Posicion},
    analizar_caracteres(Resto, Posicion + 1, [Token | Acumulado]);


%% Si encuentra un dígito, llama a tomar_mientras para reunir
%% todos los dígitos consecutivos y formar un solo número.
analizar_caracteres([C | Resto], Posicion, Acumulado)
  when C >= $0, C =< $9 ->
    {Lexema, Pendientes} = tomar_mientras([C | Resto], fun es_digito/1, []),
    Token = {numero, Lexema, Posicion},
    analizar_caracteres(Pendientes, Posicion + length(Lexema),
                        [Token | Acumulado]);


%% Para cualquier otro carácter, comprueba si es una letra.
analizar_caracteres([C | Resto], Posicion, Acumulado) ->
    case es_letra(C) of
        true ->
            %% Si es una letra, reúne todas las letras consecutivas
            %% y las guarda como un token de tipo palabra.
            {Lexema, Pendientes} =
                tomar_mientras([C | Resto], fun es_letra/1, []),
            Token = {palabra, Lexema, Posicion},
            analizar_caracteres(Pendientes, Posicion + length(Lexema),
                                [Token | Acumulado]);

        false ->
            %% Si no es una letra, número o signo reconocido,
            %% lo registra como desconocido para no perder información.
            Token = {desconocido, [C], Posicion},
            analizar_caracteres(Resto, Posicion + 1, [Token | Acumulado])
    end.


%% Esta función reúne caracteres consecutivos mientras
%% la función recibida indique que pertenecen al mismo grupo.
%% Devuelve el texto encontrado y los caracteres que faltan por analizar.
tomar_mientras([], _Funcion, Acumulado) ->
    {lists:reverse(Acumulado), []};

tomar_mientras([C | Resto] = Todo, Funcion, Acumulado) ->
    case Funcion(C) of
        true ->
            %% Si el carácter cumple la condición, lo agrega
            %% al lexema y continúa revisando los siguientes.
            tomar_mientras(Resto, Funcion, [C | Acumulado]);

        false ->
            %% Si no cumple la condición, termina el lexema
            %% y devuelve el carácter para analizarlo después.
            {lists:reverse(Acumulado), Todo}
    end.


%% Comprueba si un carácter es un dígito entre 0 y 9.
es_digito(C) ->
    C >= $0 andalso C =< $9.


%% Comprueba si un carácter es una letra del alfabeto.
%% Incluye letras mayúsculas, minúsculas y caracteres propios
%% del español, como ñ, á, é, í, ó, ú y ü.
es_letra(C) ->
    (C >= $a andalso C =< $z) orelse
    (C >= $A andalso C =< $Z) orelse
    lists:member(C, [$á,$é,$í,$ó,$ú,$ü,$ñ,$Á,$É,$Í,$Ó,$Ú,$Ü,$Ñ]).
