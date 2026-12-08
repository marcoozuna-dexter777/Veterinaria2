<?php
    /* =====================================================================
       CONTROLADOR DE LAS VISTAS GUARDADAS DE FILTROS

       Uno solo para las 50 pantallas. La pantalla se identifica por el
       NOMBRE de la tabla, que es el atributo name de la grilla
       -<table id='tabla_datos' name='EMPLEADOS'>-, y el JS compartido lo
       lee de ahi.

       EL CODIGO DE USUARIO SALE DE LA SESION, SIEMPRE. No hay ningun
       parametro para decir "de quien". Las vistas de una persona dicen que
       mira y como trabaja, y ademas aplicar la de otro le cambiaria la
       pantalla.

       Todas las operaciones escriben o dependen de quien sos, asi que todas
       exigen POST y token CSRF. Incluso listar: con GET quedaria en el
       historial del navegador y en los logs del servidor.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/VistasGrilla.php");

    header('Content-Type: application/json; charset=utf-8');

    if (!isset($_SESSION["codusu"])) {
        http_response_code(401);
        echo json_encode(array("success" => false, "error" => "Sesion expirada"));
        exit;
    }
    $codusu = (int)$_SESSION["codusu"];

    if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
        http_response_code(405);
        echo json_encode(array("success" => false, "error" => "Metodo no permitido."));
        exit;
    }

    if (!isset($_SESSION["csrf"]) || !isset($_POST["csrf"])
        || !hash_equals($_SESSION["csrf"], $_POST["csrf"])) {
        http_response_code(403);
        echo json_encode(array("success" => false,
            "error" => "Tu sesión no es válida. Recargá la página y volvé a intentar."));
        exit;
    }

    $vg = new VistasGrilla();

    function utf8_profundo($valor) {
        if (is_array($valor)) {
            $salida = array();
            foreach ($valor as $clave => $item) { $salida[$clave] = utf8_profundo($item); }
            return $salida;
        }
        if (is_string($valor) && $valor !== '' && function_exists('mb_check_encoding')
            && !mb_check_encoding($valor, 'UTF-8')) {
            return mb_convert_encoding($valor, 'UTF-8', 'Windows-1252, ISO-8859-1');
        }
        return $valor;
    }

    function responder($arr, $codigo = 200) {
        http_response_code($codigo);
        $json = json_encode(utf8_profundo($arr));
        echo $json === false
            ? json_encode(array("success" => false, "error" => "json_encode fallo"))
            : $json;
        exit;
    }

    /* Los procedimientos levantan sus errores de negocio con THROW 50001 y
       un texto escrito para leerse. Esos pasan tal cual; cualquier otro se
       cambia por uno generico, porque el texto crudo del motor le cuenta al
       que lo lea como esta hecha la base. Se decide por el NUMERO y no
       buscando palabras, que salen en el idioma de la instancia. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    function tabla_pedida() {
        $t = isset($_POST["tabla"]) ? trim($_POST["tabla"]) : '';
        if ($t === '') {
            responder(array("success" => false,
                "error" => "No se pudo identificar la pantalla."), 400);
        }
        return $t;
    }

    function codvista_pedido() {
        $c = isset($_POST["codvista"]) ? trim($_POST["codvista"]) : '';
        if (!ctype_digit($c) || (int)$c <= 0) {
            responder(array("success" => false, "error" => "Vista inválida."), 400);
        }
        return (int)$c;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    try {
        switch ($op) {

            case "listar":
                responder(array("success" => true,
                                "vistas"  => $vg->listar($codusu, tabla_pedida())));
                break;

            case "guardar":
                $nombre = isset($_POST["nombre"]) ? trim($_POST["nombre"]) : '';

                /* 60 es el largo de la columna. Se corta aca para que el
                   usuario reciba un aviso claro en vez del error de
                   truncamiento del motor, que no dice nada. */
                if ($nombre === '') {
                    responder(array("success" => false,
                        "error" => "Ponele un nombre a la vista."), 400);
                }
                if (function_exists('mb_strlen') ? mb_strlen($nombre) > 60 : strlen($nombre) > 60) {
                    responder(array("success" => false,
                        "error" => "El nombre no puede pasar de 60 caracteres."), 400);
                }

                $r = $vg->guardar($codusu, tabla_pedida(), $nombre,
                                  !empty($_POST["predeterminada"]));
                responder(array("success"  => true,
                                "codvista" => $r ? (int)$r["codvista"] : null,
                                "nombre"   => $r ? $r["nombre"] : $nombre));
                break;

            /* aplicar y aplicar_predeterminada devuelven la MISMA forma, y
               ademas de si hubo cambio devuelven una COLUMNA DE REFERENCIA:
               uno de los filtros de la vista.

               Para que: la grilla carga por op=listar, que no mira los
               filtros guardados -la grilla arranca siempre sin filtrar-.
               Restaurar las filas en TablaTemporalFiltros no cambia lo que
               se ve. Hay que volver a llamar a filtrar, y para eso el JS
               necesita los datos de alguna columna. Con una alcanza:
               filtrar_todo arma el WHERE con todas las que el usuario tenga
               guardadas para esa tabla. */
            case "aplicar":
            case "aplicar_predeterminada":
                $r = ($op === "aplicar")
                   ? $vg->aplicar($codusu, codvista_pedido())
                   : $vg->aplicar_predeterminada($codusu, tabla_pedida());

                responder(array(
                    "success"   => true,
                    "cambio"    => $r ? (int)$r["cambio"] : 0,
                    "hay_vista" => $r && !empty($r["hay_vista"]) ? 1 : 0,
                    /* El filtro con el que el JS vuelve a pedir el listado.
                       Va en null si la vista no tiene ninguno, para que el
                       JS no intente filtrar con campos vacios. */
                    "filtro"    => ($r && !empty($r["nombretabla"])) ? array(
                        "nombretabla" => $r["nombretabla"],
                        "filtro"      => $r["filtro"],
                        "valor"       => $r["valor"],
                        "valor2"      => $r["valor2"],
                        "orden"       => $r["orden"],
                        "tipo"        => $r["tipo"]) : null));
                break;

            case "predeterminada":
                $r = $vg->marcar_predeterminada($codusu, codvista_pedido(),
                                                !empty($_POST["valor"]));
                responder(array("success" => true,
                                "predeterminada" => $r ? (int)$r["predeterminada"] : 0));
                break;

            case "borrar":
                $vg->borrar($codusu, codvista_pedido());
                responder(array("success" => true));
                break;

            default:
                responder(array("success" => false, "error" => "Operacion desconocida."), 400);
        }

    } catch (Exception $e) {
        error_log('[vistas_grilla] ' . $op . ' usu=' . $codusu . ': ' . $e->getMessage());
        responder(array("success" => false,
            "error" => mensaje_de_negocio($e, "No se pudo completar la operación.")), 400);
    }
?>
