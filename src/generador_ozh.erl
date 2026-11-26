% generador_ozh: Escribe la IR en Ozh del Manual v0.7, sección 3.4.
%
% Reglas que se tienen en cuenta:
%  1. La oración sigue el orden verbo - sujeto - objeto.
%  2. Después del verbo siempre se coloca una partícula (zi, mar o tho).
%     La que se utiliza se consulta en la base de datos.
%  3. El verbo no cambia según el tiempo. Para pasado y futuro se agrega
%     una marca al inicio de la oración.
%  4. Para negar una oración se coloca una palabra antes del verbo.
%  5. Los sustantivos no cambian a plural, la cantidad se indica con números.
%  6. En las preguntas se agrega un prefijo al verbo y la palabra
%     interrogativa se coloca al final.
%  7. El poseedor se escribe después de lo que le pertenece.
%  8. El sujeto siempre debe aparecer y no se utilizan artículos.
%
% Devuelve {ok, Texto, PalabrasUsadas} o {error, Motivo}.
-module(generador_ozh).
-export([generar/1]).

% Define el idioma que se utilizará en las consultas al vocabulario
% y a las reglas gramaticales.
-define(L, ozh).

% Recibe la representación intermedia y construye la oración en Ozh.
generar(IR) ->
    try
        % Comprueba si el tipo de oración corresponde a una pregunta.
        Pregunta = maps:get(tipo, IR) =:= pregunta,

        % Obtiene la marca gramatical que corresponde al tiempo del verbo.
        Tiempo = marca_tiempo(maps:get(tiempo, maps:get(verbo, IR))),
        
        % Comprueba si la oración tiene negación.
        % Si es verdadera, agrega la marca de negación antes del verbo.
        Negacion = case maps:get(negacion, IR) of
            true -> [{regla(negacion), []}];
            false -> []
        end,

        % Genera el verbo teniendo en cuenta si la oración es una pregunta.
        Verbo = [verbo(IR, Pregunta)],

        % Obtiene la partícula que debe ir después del verbo.
        Particula = [{particula(Pregunta), []}],
        
        % Obtiene el sujeto y el objeto de la oración.
        Sujeto = participante(maps:get(sujeto, IR)),
        Objeto = participante(maps:get(objeto, IR)),

        % Obtiene la palabra interrogativa, si la oración la necesita.
        Final = interrogativo(maps:get(interrogativo, IR)),
        
        % Organiza los elementos de la oración según el orden establecido
        % para el idioma Ozh.
        Piezas = Tiempo ++ Negacion ++ Verbo ++ Particula ++ Sujeto ++ Objeto ++ Final,
        
        % Une las palabras y marcas gramaticales para formar el texto final.
        Texto = string:join([T || {T, _} <- Piezas], " "),
        
        % Reúne las palabras utilizadas durante la generación.
        {ok, Texto, lists:append([U || {_, U} <- Piezas])}
    catch
        % Si algún elemento no se puede traducir, devuelve el motivo del error.
        throw:{no_traducible, Motivo} -> {error, Motivo}
    end.

% Devuelve la marca correspondiente al tiempo pasado.
marca_tiempo(pasado) -> [{regla(marca_pasado), []}];

% Devuelve la marca correspondiente al tiempo futuro.
marca_tiempo(futuro) -> [{regla(marca_futuro), []}];

% En el presente no se agrega ninguna marca de tiempo.
marca_tiempo(presente) -> [].

% Selecciona la partícula que se utiliza en las oraciones interrogativas.
particula(true) -> regla(particula_pregunta);

% Selecciona la partícula que se utiliza en los enunciados.
particula(false) -> regla(particula_enunciado).

% Busca la palabra correspondiente al verbo en el vocabulario.
verbo(IR, Pregunta) ->
    {Base, Uso} = palabra(maps:get(concepto, maps:get(verbo, IR))),
    
    % Si es una pregunta, agrega el prefijo interrogativo al verbo.
    % Si no es una pregunta, conserva la palabra sin modificaciones.
    case Pregunta of
        true -> {regla(prefijo_pregunta) ++ Base, Uso};
        false -> {Base, Uso}
    end.

% Obtiene la palabra interrogativa que debe aparecer al final.
% Si no hay palabra interrogativa, no agrega ningún elemento.
interrogativo(ninguno) -> [];

% Si existe un concepto interrogativo, busca su traducción en el vocabulario.
interrogativo(#{concepto := C}) -> [palabra(C)].

% Maneja los diferentes tipos de participantes de la oración.
% Cuando no hay participante, devuelve una lista vacía.
participante(ninguno) -> [];

% Los participantes interrogativos se colocan al final de la oración.
participante(#{clase := interrogativo}) -> [];      

% Si el participante es un pronombre, busca su traducción.
participante(#{clase := pronombre, concepto := C}) -> [palabra(C)];

% Si es un participante nominal, obtiene su cantidad, su traducción
% y su poseedor, organizándolos según las reglas del idioma.
participante(#{clase := nominal, concepto := C} = SN) ->
    cantidad(maps:get(cantidad, SN)) ++ [palabra(C)] ++ poseedor(maps:get(poseedor, SN)).

% Comprueba si la cantidad recibida es un número entero.
cantidad(N) when is_integer(N) ->
    % Solicita al módulo de números la representación del número en Ozh.
    case axi_numeros:generar(?L, N) of
        % Si se genera correctamente, guarda el texto y su información de origen.
        {ok, [Texto]} -> [{Texto, [{Texto, integer_to_list(N), "tabla-numeros"}]}];
        
        % Si ocurre un error al generar el número, informa el motivo.
        {error, Motivo} -> throw({no_traducible, Motivo})
    end;

% Si no se recibe un número entero, no agrega una cantidad.
cantidad(_) -> [].

% Cuando no hay poseedor, no agrega ningún elemento.
poseedor(ninguno) -> [];

% Si existe un poseedor, busca su traducción en el vocabulario.
poseedor(Pronombre) -> [palabra(Pronombre)].

% Busca la traducción de un concepto en el vocabulario del idioma Ozh.
palabra(Concepto) ->
    case axi_lexico:traducir(?L, Concepto) of
        % Si encuentra la palabra, devuelve su texto y los datos
        % utilizados para registrar de dónde se obtuvo la traducción.
        {ok, #{palabra := P, significado := S, fuente := F}} -> {P, [{P, S, F}]};
        
        % Si no encuentra una traducción, genera un error con su motivo.
        {error, Motivo} -> throw({no_traducible, Motivo})
    end.

% Consulta en la base de datos la marca gramatical solicitada
% para el idioma Ozh.
regla(Nombre) -> axi_lexico:regla(?L, Nombre).