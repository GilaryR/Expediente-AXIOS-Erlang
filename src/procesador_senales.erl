
-module(procesador_senales).

% Funciones que se pueden utilizar desde otros módulos.
-export([procesar_archivo/0, procesar_archivo/1,
         mostrar_resultados/0, mostrar_resultados/1]).


% ============================================================
% 1. PROCESAMIENTO DEL ARCHIVO
% ============================================================

% Si no se indica un archivo, se procesa el archivo de señales
% correspondiente a la semana 1.
procesar_archivo() ->
    procesar_archivo("data/senales_semana1.txt").


% Recibe la ruta del archivo que contiene las señales.
procesar_archivo(Archivo) ->

    % Inicializa la base de datos DETS para poder guardar
    % las señales y las correcciones.
    _ = axi_db:iniciar(),

    % Carga el vocabulario español que utilizará el corrector.
    case corrector:cargar_vocabulario("data/vocabulario_es.txt") of

        {ok, Vocabulario} ->

            % Intenta leer el contenido del archivo de señales.
            case file:read_file(Archivo) of

                {ok, Binario} ->

                    % Convierte el contenido del archivo a una lista de caracteres.
                    Texto = unicode:characters_to_list(Binario),

                    % Divide el texto en líneas para procesarlas una por una.
                    Lineas = string:split(Texto, "\n", all),

                    % Comienza a procesar las líneas desde la primera.
                    procesar_lineas(Lineas, 1, Vocabulario, []);

                % Si ocurre un error al leer el archivo, lo devuelve.
                Error ->
                    {error, {no_se_pudo_leer_archivo, Archivo, Error}}
            end;

        % Si no se puede cargar el vocabulario, devuelve el error.
        Error ->
            {error, {no_se_pudo_cargar_vocabulario, Error}}
    end.


% ============================================================
% 2. PROCESAMIENTO DE CADA LÍNEA
% ============================================================

% Cuando ya no quedan líneas, devuelve los resultados acumulados.
% Se utiliza lists:reverse para conservar el orden original.
procesar_lineas([], _NumeroLinea, _Vocabulario, Acumulado) ->
    {ok, lists:reverse(Acumulado)};


% Procesa una línea del archivo y luego continúa con las siguientes.
procesar_lineas([LineaOriginal | Resto], NumeroLinea, Vocabulario, Acumulado) ->

    % Elimina espacios innecesarios al inicio y al final.
    Linea = string:trim(LineaOriginal),

    % Comprueba si la línea corresponde a una señal.
    case es_linea_senal(Linea) of

        false ->

            % Si no es una señal, comprueba si es una corrección.
            case lists:prefix("CORRECCION|", Linea) of

                true ->

                    % Separa los campos de la corrección.
                    case separar_correccion(Linea) of

                        {ok, Correccion} ->

                            % Registra la corrección en la base de datos.
                            case axi_db:aplicar_correccion(Correccion) of

                                ok ->
                                    % Si se aplica correctamente, continúa.
                                    procesar_lineas(Resto, NumeroLinea + 1,
                                                    Vocabulario, Acumulado);

                                {error, Razon} ->
                                    % Informa si ocurrió un error al guardar
                                    % la corrección.
                                    {error, {fallo_al_aplicar_correccion,
                                             NumeroLinea, Razon}}
                            end;

                        {error, Razon} ->
                            % Informa si la línea de corrección tiene
                            % un formato incorrecto.
                            {error, {linea_de_correccion_invalida,
                                     NumeroLinea, Razon}}
                    end;

                false ->
                    % Si no es una señal ni una corrección, ignora la línea.
                    % Esto permite omitir comentarios y líneas vacías.
                    procesar_lineas(Resto, NumeroLinea + 1,
                                    Vocabulario, Acumulado)
            end;

        true ->

            % Si es una señal, separa sus campos.
            case separar_senal(Linea) of

                {ok, Senal} ->

                    % Envía la señal para realizar su análisis.
                    case procesar_senal(Senal, Vocabulario) of

                        {ok, Resultado} ->

                            % Guarda el resultado procesado en la base de datos.
                            case axi_db:guardar_senal(Resultado) of

                                ok ->
                                    % Si se guardó correctamente, agrega
                                    % el resultado a la lista acumulada.
                                    procesar_lineas(Resto, NumeroLinea + 1,
                                                    Vocabulario,
                                                    [Resultado | Acumulado]);

                                {error, Razon} ->
                                    % Informa si ocurrió un error al guardar.
                                    {error, {fallo_al_guardar_senal,
                                             NumeroLinea, Razon}}
                            end;

                        {error, Razon} ->
                            % Informa si ocurrió un error durante el análisis.
                            {error, {fallo_al_procesar_linea, NumeroLinea, Razon}}
                    end;

                {error, Razon} ->
                    % Informa si la señal no tiene los campos esperados.
                    {error, {linea_de_senal_invalida, NumeroLinea, Razon}}
            end
    end.


% ============================================================
% 3. IDENTIFICACIÓN Y SEPARACIÓN DE DATOS
% ============================================================

% Comprueba si una línea comienza con SENAL|.
% Así se identifica cuáles líneas contienen señales.
es_linea_senal(Linea) ->
    lists:prefix("SENAL|", Linea).


% Separa los datos de una corrección utilizando el símbolo |.
separar_correccion(Linea) ->
    case string:split(Linea, "|", all) of

        % Una corrección debe tener cinco campos.
        ["CORRECCION", Lengua, Palabra, Anterior, Nuevo] ->

            % Organiza los datos en un mapa para facilitar su consulta.
            {ok, #{lengua => string:lowercase(string:trim(Lengua)),
                   palabra => string:trim(Palabra),
                   significado_anterior => string:trim(Anterior),
                   significado_nuevo => string:trim(Nuevo)}};

        % Si no tiene cinco campos, devuelve un error.
        _ -> {error, se_esperaban_cinco_campos}
    end.


% Separa los datos de una señal utilizando el símbolo |.
separar_senal(Linea) ->
    case string:split(Linea, "|", all) of

        % Una señal debe contener cinco campos.
        ["SENAL", DiaTexto, Voz, Transcripcion, Salida] ->

            % Intenta convertir el día de texto a un número entero.
            try list_to_integer(string:trim(DiaTexto)) of

                Dia ->

                    % Guarda los datos de la señal en un mapa.
                    {ok, #{dia => Dia,
                           voz => string:lowercase(string:trim(Voz)),
                           transcripcion_original => string:trim(Transcripcion),
                           salida_decodificador => string:trim(Salida)}}

            catch

                % Si el día no se puede convertir, devuelve un error.
                _:_ -> {error, dia_no_numerico}
            end;

        % Si la línea no tiene los cinco campos esperados, informa el error.
        _ ->
            {error, se_esperaban_cinco_campos}
    end.


% ============================================================
% 4. ANÁLISIS DE UNA SEÑAL
% ============================================================

% Recibe una señal y el vocabulario cargado anteriormente.
procesar_senal(Senal, Vocabulario) ->

    % Obtiene el texto que produjo el decodificador.
    Salida = maps:get(salida_decodificador, Senal),

    % Normaliza el texto para prepararlo para el análisis.
    Normalizada = normalizador:normalizar(Salida),

    % Envía el texto normalizado al analizador léxico.
    case lexer_es:analizar(Normalizada) of

        {ok, Tokens} ->

            % Analiza cada token utilizando el corrector y la morfología.
            DetalleTokens = analizar_tokens(Tokens, Vocabulario, []),

            % Agrega al mapa original el texto normalizado,
            % los tokens y sus respectivos análisis.
            {ok, Senal#{normalizada => Normalizada,
                        tokens => Tokens,
                        detalle_tokens => DetalleTokens}};

        % Si el análisis léxico falla, devuelve el error.
        Error ->
            {error, {error_en_lexer, Error}}
    end.


% ============================================================
% 5. ANÁLISIS DE LOS TOKENS
% ============================================================

% Caso base: cuando no quedan tokens, devuelve los resultados
% acumulados en el orden en que fueron analizados.
analizar_tokens([], _Vocabulario, Acumulado) ->
    lists:reverse(Acumulado);


% Si el token es una palabra, se analiza con el corrector
% y posteriormente con el módulo de morfología.
analizar_tokens([{palabra, Palabra, Posicion} | Resto], Vocabulario, Acumulado) ->

    % Comprueba si la palabra está bien escrita o necesita corrección.
    Correccion = corrector:corregir(Palabra, Vocabulario),

    % Obtiene la palabra corregida cuando existe una sugerencia válida.
    PalabraParaAnalizar = palabra_corregida(Correccion, Palabra),

    % Comprueba si la palabra corresponde a un verbo reconocido.
    Morfologia = analizar_morfologia(PalabraParaAnalizar),

    % Organiza toda la información de la palabra en un mapa.
    Detalle = #{tipo => palabra,
                lexema => Palabra,
                posicion => Posicion,
                correccion => Correccion,
                morfologia => Morfologia},

    % Continúa con los demás tokens.
    analizar_tokens(Resto, Vocabulario, [Detalle | Acumulado]);


% Si el token es un número, registra su valor y posición.
% No necesita corrección ni análisis morfológico.
analizar_tokens([{numero, Numero, Posicion} | Resto], Vocabulario, Acumulado) ->

    Detalle = #{tipo => numero,
                lexema => Numero,
                posicion => Posicion,
                correccion => no_aplica,
                morfologia => no_aplica},

    analizar_tokens(Resto, Vocabulario, [Detalle | Acumulado]);


% Si el token es un signo de puntuación, registra su información.
analizar_tokens([{signo, Signo, Posicion} | Resto], Vocabulario, Acumulado) ->

    Detalle = #{tipo => signo,
                lexema => Signo,
                posicion => Posicion,
                correccion => no_aplica,
                morfologia => no_aplica},

    analizar_tokens(Resto, Vocabulario, [Detalle | Acumulado]);


% Si el token es desconocido, también registra el carácter
% y su posición, pero no aplica corrección ni morfología.
analizar_tokens([{desconocido, Caracter, Posicion} | Resto], Vocabulario, Acumulado) ->

    Detalle = #{tipo => desconocido,
                lexema => Caracter,
                posicion => Posicion,
                correccion => no_aplica,
                morfologia => no_aplica},

    analizar_tokens(Resto, Vocabulario, [Detalle | Acumulado]).


% ============================================================
% 6. SELECCIÓN DE LA PALABRA PARA EL ANÁLISIS
% ============================================================

% Si la palabra es correcta, se utiliza esa misma palabra.
palabra_corregida({correcta, Palabra}, _Original) -> Palabra;

% Si el corrector encontró una corrección, utiliza la sugerencia.
palabra_corregida({corregida, Palabra}, _Original) -> Palabra;

% Si la palabra es desconocida, conserva la palabra original.
palabra_corregida({desconocida, _}, Original) -> Original;

% Para cualquier otra respuesta, también conserva la original.
palabra_corregida(_, Original) -> Original.


% ============================================================
% 7. ANÁLISIS MORFOLÓGICO
% ============================================================

% Envía la palabra al módulo de morfología para analizarla.
analizar_morfologia(Palabra) ->
    case morfologia:analizar(Palabra) of

        % Si reconoce el verbo, devuelve sus datos morfológicos.
        {ok, Datos} -> {verbo_reconocido, Datos};

        % Si no reconoce el verbo, indica que no fue identificado.
        {error, verbo_no_reconocido} -> no_reconocido;

        % Si ocurre otro error, conserva la razón del error.
        {error, Razon} -> {error, Razon};

        % Si recibe una respuesta diferente a las anteriores,
        % la registra como una respuesta inesperada.
        Otro -> {respuesta_inesperada, Otro}
    end.


% ============================================================
% 8. MOSTRAR LOS RESULTADOS
% ============================================================

% Si no se indica un archivo, muestra los resultados
% del archivo de señales de la semana 1.
mostrar_resultados() ->
    mostrar_resultados("data/senales_semana1.txt").


% Procesa el archivo y muestra los resultados en consola.
mostrar_resultados(Archivo) ->
    case procesar_archivo(Archivo) of

        {ok, Resultados} ->

            % Imprime el informe de las señales procesadas.
            imprimir_resultados(Resultados),
            {ok, Resultados};

        % Si el procesamiento falla, devuelve el error.
        Error ->
            Error
    end.


% ============================================================
% 9. IMPRESIÓN DEL INFORME GENERAL
% ============================================================

% Muestra un encabezado, el total de señales y cada señal procesada.
imprimir_resultados(Resultados) ->
    io:format("~n========== PROCESAMIENTO DE SENALES =========~n"),

    % Calcula cuántas señales fueron procesadas.
    io:format("Total de senales procesadas: ~B~n", [length(Resultados)]),

    % Recorre la lista e imprime cada señal.
    lists:foreach(fun imprimir_senal/1, Resultados),

    % Muestra el final del informe.
    io:format("~n============= FIN DEL PROCESAMIENTO =========~n").


% ============================================================
% 10. IMPRESIÓN DE CADA SEÑAL
% ============================================================

% Muestra la información principal de una señal.
imprimir_senal(Senal) ->
    io:format("~n---------------------------------------------~n"),

    % Muestra el día y la lengua o voz de la señal.
    io:format("Dia: ~B | Voz: ~ts~n",
              [maps:get(dia, Senal), maps:get(voz, Senal)]),

    % Muestra la transcripción original recibida.
    io:format("Transcripcion original: ~ts~n",
              [maps:get(transcripcion_original, Senal)]),

    % Muestra el texto producido por el decodificador.
    io:format("Salida del decodificador: ~ts~n",
              [maps:get(salida_decodificador, Senal)]),

    % Muestra el texto después de la normalización.
    io:format("Texto normalizado: ~ts~n", [maps:get(normalizada, Senal)]),

    % Indica que a continuación se mostrarán los tokens.
    io:format("Tokens y analisis:~n"),

    % Recorre e imprime el análisis de cada token.
    lists:foreach(fun imprimir_token/1, maps:get(detalle_tokens, Senal)).


% Imprime la información de un token.
imprimir_token(Detalle) ->

    % Muestra el lexema, su tipo y su posición.
    io:format("  - ~ts [~p, posicion ~B]~n",
              [maps:get(lexema, Detalle), maps:get(tipo, Detalle),
               maps:get(posicion, Detalle)]),

    % Si el token es una palabra, también muestra
    % el resultado del corrector y del análisis morfológico.
    case maps:get(tipo, Detalle) of

        palabra ->
            io:format("      Corrector: ~tp~n", [maps:get(correccion, Detalle)]),
            io:format("      Morfologia: ~tp~n", [maps:get(morfologia, Detalle)]);

        % Para números, signos y caracteres desconocidos,
        % no imprime información adicional.
        _ -> ok
    end.
