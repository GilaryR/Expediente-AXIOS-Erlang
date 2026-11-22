-module(traductor).
-export([traducir/1]).

traducir(TextoOriginal) ->
    Resultado = case parser_es:analizar(TextoOriginal) of
        {ok, IR} -> traducir_ir(TextoOriginal, IR);
        {error, Razon} -> #{texto_original => TextoOriginal,
                            estado => rechazada,
                            explicacion => Razon,
                            traducciones => #{kethari => no_generada,
                                              ozh => no_generada}}
    end,
    _ = axi_db:registrar_pregunta(Resultado),
    {ok, Resultado}.

traducir_ir(Original, IR) ->
    K = generar_y_validar(kethari, generador_kethari:generar(IR), IR),
    O = generar_y_validar(ozh, generador_ozh:generar(IR), IR),
    Ambas = valida(K) andalso valida(O),
    #{texto_original => Original, representacion_intermedia => IR,
      estado => case Ambas of true -> aprobada; false -> no_aprobada end,
      traducciones => #{kethari => K, ozh => O}}.

generar_y_validar(_Lengua, {error, Razon}, _IR) -> {error, Razon};
generar_y_validar(Lengua, {ok, Texto}, IR) ->
    case validador_alien:validar(Lengua, Texto, IR) of
        {ok, valida} -> {ok, Texto, valida};
        {error, Razon} -> {error, {validacion_fallida, Razon, Texto}}
    end.

valida({ok, _, valida}) -> true;
valida(_) -> false.
