<?php
    /* =====================================================================
       CONTROLADOR DE CLIENTES

       Mismos controles que controladores/recepciones.php e inventarios.php:

       - el usuario sale de la SESION, nunca del POST;
       - las operaciones que escriben exigen POST y token CSRF;
       - todo endpoint responde SIEMPRE un JSON con "success" explicito;
       - respuesta_json() convierte a UTF-8 antes de serializar, porque
         json_encode() devuelve false ante un byte invalido.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Clientes.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $cli = new Clientes();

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

    function respuesta_json($valor) {
        $json = json_encode(utf8_profundo($valor));
        if ($json === false) {
            $json = json_encode(array("error" => "json_encode fallo: " . json_last_error_msg()));
        }
        return $json;
    }

    /* Los procedimientos levantan sus errores de negocio con THROW 50001 y
       un texto escrito para leerse ("El documento 12345 ya esta cargado en
       el cliente Juan Perez"). Esos pasan tal cual.

       Cualquier otro error -un timeout, una FK, un nombre de columna- se
       cambia por uno generico: el texto crudo del motor le cuenta al que lo
       lea como esta hecha la base. El detalle va al log. Se decide por el
       NUMERO de error y no buscando palabras en el mensaje, que sale en el
       idioma de la instancia. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    function entero_o_null($v) {
        $v = trim((string)$v);
        return ($v !== '' && ctype_digit($v) && (int)$v > 0) ? (int)$v : null;
    }


/* =========================================================================
   EL DIGITO VERIFICADOR DEL RUC  -  MODULO 11 DE LA DNIT

   Cada digito por un factor de 2 a 11 empezando por la DERECHA, se suman los
   productos, y el resto de dividir por 11 da el digito: si el resto es mayor
   que 1 el DV es 11 menos el resto, y si es 0 o 1 el DV es 0.

   Los RUC viejos que terminan en letra reemplazan esa letra por su codigo
   ASCII antes de calcular.

   Es la misma regla que dbo.DigitoVerificadorRUC en SQL Server. Estan las
   dos a proposito: esta da el mensaje lindo en pantalla, y la de la base
   cierra la puerta si alguien le pega al endpoint de frente.

   NO ESTA PROBADA CONTRA UN RUC REAL de este sistema: los ocho RUC cargados
   en Proveedores son de prueba y ninguno trae digito. Lo que si se verifico
   es que implementa la regla: 80012345 da 0, 1 da 9, 2 da 7, 80000000 da 5.
   Si algun RUC de verdad no pasa, es esta funcion la que hay que ajustar
   -y la de SQL Server-, no el RUC del cliente.
   ========================================================================= */
function digito_verificador_ruc($base) {
    $limpio = '';
    $base = (string)$base;

    for ($i = 0; $i < strlen($base); $i++) {
        $ch = $base[$i];
        if ($ch >= '0' && $ch <= '9') {
            $limpio .= $ch;
        } else if (ctype_alpha($ch)) {
            $limpio .= (string)ord(strtoupper($ch));
        }
        /* Puntos, guiones y espacios se descartan. */
    }

    if ($limpio === '') { return null; }

    $suma = 0;
    $factor = 2;
    for ($i = strlen($limpio) - 1; $i >= 0; $i--) {
        $suma += (int)$limpio[$i] * $factor;
        $factor++;
        if ($factor > 11) { $factor = 2; }
    }

    $resto = $suma % 11;
    return $resto > 1 ? 11 - $resto : 0;
}

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "eliminar");

    if (in_array($op, $operacionesQueEscriben, true)) {

        header('Content-Type: application/json; charset=utf-8');

        if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
            http_response_code(405);
            echo json_encode(array("success" => false, "error" => "Metodo no permitido."));
            exit;
        }

        if (!isset($_SESSION["csrf"]) || !isset($_POST["csrf"])
            || !hash_equals($_SESSION["csrf"], $_POST["csrf"])) {
            http_response_code(403);
            echo json_encode(array("success" => false,
                "error" => "Tu sesion no es valida. Recarga la pagina y volve a intentar."));
            exit;
        }
    }

    switch($op){

        /* ---------------------------------------------------------------
           LISTADO para DataTables
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            try {
                foreach ($cli->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* Primera celda: el checkbox de seleccion. DataTables
                       mapea aaData POR POSICION: una columna que el servidor
                       no manda revienta con "Requested unknown parameter". */
                    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[clientes] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de clientes."));
                break;
            }

            /* El MISMO draw que mando el cliente: DataTables descarta en
               silencio una respuesta con draw menor al que espera. */
            $draw = 1;
            if (isset($_POST["draw"]))      { $draw = intval($_POST["draw"]); }
            elseif (isset($_GET["draw"]))   { $draw = intval($_GET["draw"]); }
            elseif (isset($_POST["sEcho"])) { $draw = intval($_POST["sEcho"]); }
            elseif (isset($_GET["sEcho"]))  { $draw = intval($_GET["sEcho"]); }

            $total = count($data);
            echo respuesta_json(array(
                "draw" => $draw, "sEcho" => $draw,
                "recordsTotal" => $total, "recordsFiltered" => $total,
                "iTotalRecords" => $total, "iTotalDisplayRecords" => $total,
                "aaData" => $data));
            break;

        /* ---------------------------------------------------------------
           ABRIR UN CLIENTE (cabecera + sus mascotas)
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codclie"]) ? trim($_REQUEST["codclie"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar el cliente."));
                break;
            }

            try {
                $r = $cli->get_x_id((int)$codigo);
                if ($r["cliente"] === null) {
                    echo respuesta_json(array("error" => "No se encontro el cliente."));
                    break;
                }
                $c = $r["cliente"];
                $c["mascotas"] = $r["mascotas"];
                $c["dado_de_baja"] = !empty($c["fecha_baja"]);
                echo respuesta_json($c);
            } catch (Exception $e) {
                error_log('[clientes] buscar ' . $codigo . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos del cliente."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR (alta y edicion)
           --------------------------------------------------------------- */
        case "guardar":

            $codclie = isset($_POST["codclie"]) ? trim($_POST["codclie"]) : '';
            $nomclie = isset($_POST["nomclie"]) ? trim($_POST["nomclie"]) : '';

            if ($nomclie === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nombre del cliente es obligatorio."));
                break;
            }

            /* Se recorta a lo que entra en la columna. La alternativa -dejar
               que SQL Server trunque- guarda un nombre a medias sin avisar. */
            $direclie    = isset($_POST["direclie"])    ? substr(trim($_POST["direclie"]), 0, 200)    : '';
            $telclie     = isset($_POST["telclie"])     ? substr(trim($_POST["telclie"]), 0, 25)      : '';
            $telclie2    = isset($_POST["telclie2"])    ? substr(trim($_POST["telclie2"]), 0, 25)     : '';
            $mailclie    = isset($_POST["mailclie"])    ? substr(trim($_POST["mailclie"]), 0, 100)    : '';
            $observacion = isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 500) : '';
            $nomclie     = substr($nomclie, 0, 100);

            /* El mail se controla solo si se cargo: es opcional. Un mail mal
               escrito no rompe nada hoy, pero el dia que se manden recordatorios
               de vacuna, si. */
            if ($mailclie !== '' && !filter_var($mailclie, FILTER_VALIDATE_EMAIL)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El correo no parece valido. Revisalo o dejalo vacio."));
                break;
            }

            /* ------------------- LOS CAMPOS FISCALES -------------------

               Se validan ACA y tambien en el procedimiento. No es repetir al
               azar: el procedimiento es la ultima puerta y tiene que cerrar
               igual si alguien le pega al endpoint de frente, pero el mensaje
               que ve el usuario sale mucho mejor desde aca -el del motor
               llega envuelto en el texto de un THROW-. */
            $tipo_documento = isset($_POST["tipo_documento"]) ? strtoupper(trim($_POST["tipo_documento"])) : '';
            $razon_social   = isset($_POST["razon_social"])   ? substr(trim($_POST["razon_social"]), 0, 200) : '';
            $condicion_iva  = isset($_POST["condicion_iva"])  ? strtoupper(trim($_POST["condicion_iva"]))    : '';

            /* El RUC se guarda sin puntos ni guiones, igual que en el
               procedimiento: si no, "80012345" y "80.012.345" entran como dos
               clientes distintos y el control de repetidos no los ve. */
            $ruc = isset($_POST["ruc"]) ? trim($_POST["ruc"]) : '';
            $ruc = substr(str_replace(array('.', '-', ' '), '', $ruc), 0, 20);

            $dv_crudo = isset($_POST["dv"]) ? trim($_POST["dv"]) : '';
            $dv = ($dv_crudo !== '' && ctype_digit($dv_crudo) && (int)$dv_crudo <= 9)
                  ? (int)$dv_crudo : null;

            $tipos_validos = array('', 'RUC', 'CI', 'PAS', 'SIN');
            if (!in_array($tipo_documento, $tipos_validos, true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El tipo de documento tiene que ser RUC, CI, Pasaporte o Sin documento."));
                break;
            }

            $condiciones_validas = array('', 'CONTRIBUYENTE', 'NO_CONTRIBUYENTE', 'EXTERIOR');
            if (!in_array($condicion_iva, $condiciones_validas, true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La condicion frente al IVA no es valida."));
                break;
            }

            if (in_array($tipo_documento, array('RUC', 'CI', 'PAS'), true) && $ruc === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Elegiste tipo de documento " . $tipo_documento . " y no cargaste el numero."));
                break;
            }

            if ($tipo_documento === 'SIN' && $ruc !== '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Marcaste \"sin documento\" pero cargaste un numero. Elegi una de las dos cosas."));
                break;
            }

            if (in_array($tipo_documento, array('CI', 'PAS'), true) && $dv !== null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Una cedula o pasaporte no lleva digito verificador."));
                break;
            }

            if ($tipo_documento === 'RUC') {
                if ($dv === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false,
                        "error" => "Un RUC necesita su digito verificador."));
                    break;
                }
                $esperado = digito_verificador_ruc($ruc);
                if ($esperado !== null && $dv !== $esperado) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false,
                        "error" => "El digito verificador no corresponde al RUC " . $ruc
                                 . ". Para ese numero el digito es " . $esperado . "."));
                    break;
                }
            }

            try {
                $r = $cli->guardar($codigo_usuario_sesion,
                                   ctype_digit($codclie) && (int)$codclie > 0 ? (int)$codclie : null,
                                   $nomclie, $direclie, $telclie, $telclie2, $mailclie,
                                   entero_o_null(isset($_POST["codciu"])  ? $_POST["codciu"]  : ''),
                                   entero_o_null(isset($_POST["codesta"]) ? $_POST["codesta"] : ''),
                                   $observacion,
                                   $tipo_documento, $ruc, $dv, $razon_social, $condicion_iva);

                echo respuesta_json(array(
                    "success" => true,
                    "codclie" => is_array($r) && isset($r["codclie"]) ? (int)$r["codclie"] : null,
                    "nomclie" => is_array($r) && isset($r["nomclie"]) ? $r["nomclie"] : null,
                    "era_alta" => !(ctype_digit($codclie) && (int)$codclie > 0)
                ));
            } catch (Exception $e) {
                error_log('[clientes] guardar ' . $codclie . ': ' . $e->getMessage());

                /* SI FALTA CORRER EL SCRIPT, DECIRLO EN CASTELLANO.

                   Esta pantalla manda ahora cinco parametros fiscales a
                   GuardarCliente. Si el procedimiento de la base todavia es
                   el de once parametros, SQL Server contesta algo como
                   "@tipo_documento no es un parametro de GuardarCliente" o
                   "tiene demasiados argumentos especificados": cierto, pero
                   inentendible desde el mostrador. */
                $crudo = $e->getMessage();
                if (stripos($crudo, 'tipo_documento')      !== false
                    || stripos($crudo, 'razon_social')     !== false
                    || stripos($crudo, 'condicion_iva')    !== false
                    || stripos($crudo, 'demasiados argumentos') !== false
                    || stripos($crudo, 'too many arguments')    !== false) {

                    http_response_code(500);
                    echo respuesta_json(array("success" => false,
                        "error" => "Falta correr conexion/base_fiscal_pantallas.sql en la base: "
                                 . "el procedimiento GuardarCliente todavia no acepta los datos "
                                 . "fiscales. No se guardo nada."));
                    break;
                }

                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el cliente. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ELIMINAR = baja logica
           --------------------------------------------------------------- */
        case "eliminar":
            $codigo = isset($_POST["codclie"]) ? trim($_POST["codclie"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Cliente invalido."));
                break;
            }

            try {
                $cli->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[clientes] eliminar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar de baja el cliente.")));
            }
            break;

        /* ---------------------------------------------------------------
           BUSCADOR (lo usa el combo de dueno en Mascotas)
           --------------------------------------------------------------- */
        case "buscar_texto":
            header('Content-Type: application/json; charset=utf-8');

            $texto = isset($_REQUEST["q"]) ? trim($_REQUEST["q"]) : '';
            if (strlen($texto) < 2) {
                echo respuesta_json(array("success" => true, "clientes" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true, "clientes" => $cli->buscar_texto($texto)));
            } catch (Exception $e) {
                error_log('[clientes] buscar_texto: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron buscar los clientes."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
