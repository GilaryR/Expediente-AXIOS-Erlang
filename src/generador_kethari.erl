-module(generador_kethari).
-export([generar/1]).

% Función principal: recibe la representación intermedia (IR)
% y genera una oración traducida al idioma Kethari.
generar(IR) ->
    % Obtiene el sujeto, complemento y verbo de la oración.
    case {sujeto(IR), complemento(IR), verbo(IR)} of
        {{ok, Sujeto}, {ok, Objeto}, {ok, Verbo}} ->

            % Busca la palabra interrogativa en el diccionario.
            Inter = palabra_interrogativa(maps:get(interrogativo, IR)),

            % Comprueba si la oración es una pregunta.
            Q = maps:get(tipo, IR) =:= pregunta,

            % Si "quién" cumple el papel de sujeto, no se repite el sujeto.
            SujetoEnFrase = case {maps:get(interrogativo, IR),
                                maps:get(rol_interrogativo, IR)} of
                {"quien", sujeto} -> [];
                _ -> [Sujeto]
            end,

            % Construye la oración en el orden:
            % Interrogativo + Sujeto + Complemento + Verbo.
            % Si es pregunta, agrega "ka" al final.
            Partes = Inter ++ SujetoEnFrase ++ Objeto ++ [Verbo] ++
                     case Q of true -> ["ka"]; false -> [] end,

            % Une todas las palabras separándolas por espacios.
            {ok, string:join(Partes, " ")};

        % Devuelve el error correspondiente si falla
        % la generación del sujeto, complemento o verbo.
        {{error, R}, _, _} -> {error, R};
        {_, {error, R}, _} -> {error, R};
        {_, _, {error, R}} -> {error, R}
    end.

% --------------------------------------------------
% GENERACIÓN DEL SUJETO
% --------------------------------------------------

sujeto(IR) ->
    % Obtiene el sujeto desde la representación intermedia.
    SujetoIR = maps:get(sujeto, IR),

    % Comprueba si el sujeto está escrito explícitamente.
    Datos = case maps:get(sujeto_explicito, IR) of
        true when is_map(SujetoIR) -> sujeto_nominal(SujetoIR);
        true -> axi_lexico:buscar_es(SujetoIR);

        % Si no está explícito, conserva los datos
        % necesarios para inferir el pronombre.
        false -> {ok, #{es => SujetoIR}}
    end,

    case Datos of
        {ok, #{es := P} = D} ->

            % Trata especialmente el pronombre "nosotros/nosotras".
            % Su traducción cambia dependiendo del tiempo verbal.
            case P =:= "nosotros" orelse P =:= "nosotras" of
                true ->
                    case maps:get(tiempo, maps:get(verbo, IR)) of
                        pasado -> {ok, "anir"};
                        _ -> {ok, "anul"}
                    end;

                % Si existe una traducción directa en Kethari,
                % la utiliza; de lo contrario, infiere el pronombre.
                _ -> case maps:find(kethari, D) of
                {ok, K} -> {ok, K};
                error -> inferir_pronombre(P, IR)
            end
            end;
        Error -> Error
    end.

% --------------------------------------------------
% GENERACIÓN DE SUJETOS NOMINALES
% --------------------------------------------------

sujeto_nominal(#{lema := Lema} = N) ->

    % Busca el sustantivo en el diccionario español-Kethari.
    case axi_lexico:buscar_es(Lema) of
        {ok, D} ->
            Base = maps:get(kethari, D),

            % Comprueba si el sustantivo tiene equivalencia
            % y genera la expresión numérica correspondiente.
            case {Base, axi_numeros:generar(kethari, maps:get(numero, N))} of
                {"-", _} -> {error, {sin_equivalencia_kethari, Lema}};

                {_, {ok, Numeros}} ->

                    % Agrega "esh" cuando el sustantivo está en plural.
                    Nome = case maps:get(plural, N) of
                        true -> Base ++ "esh";
                        false -> Base
                    end,

                    % Agrega el marcador de posesión si existe.
                    Poss = case maps:get(posesion, N) of
                        undefined -> [];
                        P -> [axi_lexico:posesivo(P, singular)]
                    end,

                    % Une posesivo, número y sustantivo.
                    {ok, string:join(Poss ++ Numeros ++ [Nome], " ")};

                {_, Error} -> Error
            end;
        Error -> Error
    end.

% --------------------------------------------------
% INFERENCIA DE PRONOMBRES
% --------------------------------------------------

% Determina el pronombre Kethari según la persona y el número.
% También tiene en cuenta el pasado para la primera persona plural.

inferir_pronombre(#{persona := primera, numero := singular}, _) ->
    {ok, "an"};

inferir_pronombre(#{persona := segunda, numero := singular}, _) ->
    {ok, "ul"};

inferir_pronombre(#{persona := primera, numero := plural, tiempo := pasado}, _) ->
    {ok, "anir"};

inferir_pronombre(#{persona := primera, numero := plural}, _) ->
    {ok, "anul"};

inferir_pronombre(#{persona := segunda, numero := plural}, _) ->
    {ok, "ulesh"};

inferir_pronombre(#{persona := tercera, numero := plural}, _) ->
    {ok, "iresh"};

% Si no coincide con ningún caso anterior, utiliza "ir".
inferir_pronombre(_, _) -> {ok, "ir"}.

% --------------------------------------------------
% GENERACIÓN DEL COMPLEMENTO
% --------------------------------------------------

complemento(IR) ->

    % Comprueba si la oración tiene un complemento.
    case maps:get(complemento, IR) of
        undefined -> {ok, []};

        #{lema := Lema} = C ->

            % Busca el complemento en el diccionario.
            case axi_lexico:buscar_es(Lema) of
                {ok, D} ->
                    Base = maps:get(kethari, D),

                    % Verifica que exista una traducción.
                    case Base of
                        "-" -> {error, {sin_equivalencia_kethari, Lema}};

                        _ ->

                            % Genera el número si el complemento lo necesita.
                            case numero(maps:get(numero, C)) of
                                {ok, N} ->

                                    % Agrega "esh" para formar el plural.
                                    Nombre = case maps:get(plural, C) of
                                        true -> Base ++ "esh";
                                        false -> Base
                                    end,

                                    % Agrega el posesivo cuando existe.
                                    case maps:get(posesion, IR) of
                                        undefined -> {ok, N ++ [Nombre]};
                                        P -> {ok, [axi_lexico:posesivo(P, singular)] ++
                                                 N ++ [Nombre]}
                                    end;

                                Error -> Error
                            end
                    end;
                Error -> Error
            end
    end.

% --------------------------------------------------
% GENERACIÓN DEL NÚMERO
% --------------------------------------------------

% Si no hay número, devuelve una lista vacía.
numero(undefined) -> {ok, []};

% Si existe un número, solicita su traducción al módulo axi_numeros.
numero(N) -> axi_numeros:generar(kethari, N).

% --------------------------------------------------
% GENERACIÓN DEL VERBO
% --------------------------------------------------

verbo(IR) ->

    % Obtiene la raíz verbal de la representación intermedia.
    Raiz = maps:get(raiz, maps:get(verbo, IR)),

    % Busca el verbo en el diccionario.
    case axi_lexico:buscar_es(Raiz) of
        {ok, D} ->
            Base = maps:get(kethari, D),

            % Obtiene el tiempo verbal.
            Tiempo = maps:get(tiempo, maps:get(verbo, IR)),

            % Agrega el sufijo según el tiempo:
            % pasado = "ok", futuro = "ime", presente = sin sufijo.
            Sufijo = case Tiempo of
                pasado -> "ok";
                futuro -> "ime";
                _ -> ""
            end,

            % Si la oración es negativa, agrega el prefijo "nu".
            Neg = case maps:get(negacion, IR) of
                true -> "nu";
                false -> ""
            end,

            % Construye el verbo con negación, raíz y tiempo.
            {ok, Neg ++ Base ++ Sufijo};

        Error -> Error
    end.

% --------------------------------------------------
% GENERACIÓN DE PALABRAS INTERROGATIVAS
% --------------------------------------------------

% Si no existe una palabra interrogativa, no agrega nada.
palabra_interrogativa(undefined) -> [];

palabra_interrogativa(P) ->

    % Busca la palabra interrogativa en el diccionario.
    case axi_lexico:buscar_es(P) of
        {ok, D} -> [maps:get(kethari, D)];

        % Si no se encuentra, devuelve una lista vacía.
        _ -> []
    end.