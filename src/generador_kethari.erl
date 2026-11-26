%% ============================================================
%% generador_kethari: escribe la IR en Kethari (Manual v0.7, 3.3).
%%
%% Reglas que aplica:
%%  1. Orden sujeto - objeto - verbo.
%%  2. El sujeto aparece siempre (si se omitió en español, se pone el
%%     pronombre que deduce el analizador).
%%  3. Tiempo con sufijo en el verbo: pasado / futuro / nada (presente).
%%  4. Negación con prefijo en el verbo.
%%  5. Plural con sufijo en el sustantivo, también con número.
%%  6. Números delante del sustantivo.
%%  7. Preguntas terminan en la partícula; la palabra interrogativa va
%%     al principio.
%%  8. El poseedor va delante de lo poseído.
%%  9. No hay artículos.
%% Las palabras y las marcas (sufijos, partículas) salen de la base de
%% datos. Si falta una palabra, no se inventa: se devuelve la razón.
%%
%% Devuelve {ok, Texto, PalabrasUsadas} o {error, Motivo}.
%% PalabrasUsadas = [{PalabraKethari, Significado, Fuente}] y se guarda
%% en el historial ("qué se creía que significaba cada palabra").
%% ============================================================
-module(generador_kethari).
-export([generar/1]).

-define(L, kethari).

generar(IR) ->
    try
        Inicio = interrogativo(maps:get(interrogativo, IR)),
        Sujeto = participante(maps:get(sujeto, IR)),
        Objeto = participante(maps:get(objeto, IR)),
        Verbo = [verbo(IR)],
        Final = case maps:get(tipo, IR) of
            pregunta -> [{regla(particula_pregunta), []}];
            enunciado -> []
        end,
        Piezas = Inicio ++ Sujeto ++ Objeto ++ Verbo ++ Final,
        Texto = string:join([T || {T, _} <- Piezas], " "),
        {ok, Texto, lists:append([U || {_, U} <- Piezas])}
    catch
        throw:{no_traducible, Motivo} -> {error, Motivo}
    end.

%% La palabra interrogativa va al principio.
interrogativo(ninguno) -> [];
interrogativo(#{concepto := C}) -> [palabra(C)].

%% Un participante (sujeto u objeto) se convierte en una o más palabras.
participante(ninguno) -> [];
participante(#{clase := interrogativo}) -> [];      % ya está al principio
participante(#{clase := pronombre, concepto := C}) -> [palabra(C)];
participante(#{clase := nominal} = SN) ->
    poseedor(maps:get(poseedor, SN)) ++
        cantidad(maps:get(cantidad, SN)) ++
        [sustantivo(SN)].

poseedor(ninguno) -> [];
poseedor(Pronombre) -> [palabra(Pronombre)].

cantidad(N) when is_integer(N) ->
    case axi_numeros:generar(?L, N) of
        {ok, [Texto]} -> [{Texto, [{Texto, integer_to_list(N), "tabla-numeros"}]}];
        {error, Motivo} -> throw({no_traducible, Motivo})
    end;
cantidad(_) -> [].

sustantivo(#{concepto := C, plural := Plural}) ->
    {Base, Uso} = palabra(C),
    case Plural of
        true -> {Base ++ regla(sufijo_plural), Uso};
        false -> {Base, Uso}
    end.

verbo(IR) ->
    #{concepto := C, tiempo := Tiempo} = maps:get(verbo, IR),
    {Base, Uso} = palabra(C),
    Negacion = case maps:get(negacion, IR) of
        true -> regla(prefijo_negacion);
        false -> ""
    end,
    Sufijo = case Tiempo of
        pasado -> regla(sufijo_pasado);
        futuro -> regla(sufijo_futuro);
        presente -> ""
    end,
    {Negacion ++ Base ++ Sufijo, Uso}.

%% Busca el concepto en el léxico vigente.
palabra(Concepto) ->
    case axi_lexico:traducir(?L, Concepto) of
        {ok, #{palabra := P, significado := S, fuente := F}} -> {P, [{P, S, F}]};
        {error, Motivo} -> throw({no_traducible, Motivo})
    end.

regla(Nombre) -> axi_lexico:regla(?L, Nombre).
