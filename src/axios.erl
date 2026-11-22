-module(axios).
-export([main/1, ejecutar/1]).

main(Args) ->
    case ejecutar(Args) of
        ok -> halt(0);
        {ok, Valor} -> io:format("~tp~n", [Valor]), halt(0);
        {error, Razon} -> io:format(standard_error, "Error: ~tp~n", [Razon]), halt(1)
    end.

ejecutar(["cargar", Archivo]) ->
    case procesador_senales:procesar_archivo(Archivo) of
        {ok, Senales} -> {ok, #{procesadas => length(Senales), archivo => Archivo}};
        Error -> Error
    end;
ejecutar(["historial"]) -> axi_db:historial();
ejecutar(["historial", "desde", Fecha]) -> axi_db:historial(Fecha);
ejecutar(["palabra", Termino]) -> axi_db:buscar_palabra(Termino);
ejecutar(["traducir", Pregunta]) ->
    _ = axi_db:iniciar(),
    traductor:traducir(unicode:characters_to_list(Pregunta));
ejecutar(_) -> {error, uso}.
