<?php
    /* =====================================================================
       CONTROLADOR DE EMPLEADOS

       Mismos controles que controladores/usuario.php y clientes.php:

       - el usuario que hace la operacion sale de la SESION, nunca del POST.
         Los modulos viejos mandaban un campo oculto con el codigo de usuario,
         o sea que cualquiera podia cambiarlo desde el navegador y guardar en
         nombre de otro;
       - las operaciones que escriben exigen POST y token CSRF;
       - todo endpoint responde SIEMPRE un JSON con "success" explicito. Los
         modulos viejos no respondian nada en guardar ni en eliminar: la
         pantalla no tenia como saber si habia salido bien, y mostraba que si
         aunque el procedimiento hubiera fallado;
       - respuesta_json() convierte a UTF-8 antes de serializar, porque
         json_encode() devuelve false ante un byte invalido y la respuesta
         llegaria vacia.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Empleados.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $emp = new Empleados();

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

    /* Los procedimientos levantan sus errores de negocio con THROW 50001 y un
       texto escrito para leerse ("Ya hay otro empleado con esa cedula"). Esos
       pasan tal cual.

       Cualquier otro error -un timeout, una clave foranea, un nombre de
       columna- se cambia por uno generico: el texto crudo del motor le cuenta
       al que lo lea como esta hecha la base. El detalle va al log.

       Se decide por el NUMERO de error y no buscando palabras en el mensaje,
       que sale en el idioma de la instancia. */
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

    function texto_o_null($v, $max) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        return function_exists('mb_substr') ? mb_substr($v, 0, $max) : substr($v, 0, $max);
    }

    /* Una fecha de <input type="date">, que siempre manda AAAA-MM-DD sin
       importar como se vea en pantalla. Devuelve false -y no null- cuando el
       texto no sirve, para poder distinguir "vino vacio" de "vino mal".

       Se exige ese formato y ademas se comprueba que el dia EXISTA:
       checkdate() rechaza 2026-02-30, que la expresion regular deja pasar y
       SQL Server recibiria como texto invalido, con un error del motor que
       no le dice nada a nadie.

       AAAA-MM-DD es el unico formato que una columna DATE de SQL Server lee
       igual en cualquier idioma de la instancia. Con 07/12/2026 el motor
       entiende julio o diciembre segun como este configurado, y ninguna de
       las dos lecturas falla: guarda la fecha equivocada y no avisa. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $p)) { return false; }
        if (!checkdate((int)$p[2], (int)$p[3], (int)$p[1]))     { return false; }
        return $v;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "eliminar", "reactivar");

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
                foreach ($emp->get_empleados() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* Sin columnas de Editar ni Eliminar: el empleado se abre
                       haciendo clic en su nombre y la baja esta adentro del
                       modal, como en Clientes.

                       DataTables mapea aaData POR POSICION: una celda de mas
                       revienta con "Requested unknown parameter", y una de
                       menos deja la fila corrida. Las celdas que salen de aca
                       tienen que ser exactamente tantas como <th> imprime
                       vistas/empleados/index.php. */
                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[empleados] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de empleados."));
                break;
            }

            /* El MISMO draw que mando el cliente: DataTables descarta en
               silencio una respuesta con draw menor al que espera, y ni
               siquiera saca el "Procesando...". */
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
           ABRIR UN EMPLEADO
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codemp"]) ? trim($_REQUEST["codemp"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar el empleado."));
                break;
            }

            try {
                $e = $emp->get_empleado_x_id((int)$codigo);
                if ($e === null) {
                    echo respuesta_json(array("error" => "No se encontro el empleado."));
                    break;
                }
                $e["dado_de_baja"] = !empty($e["fecha_baja"]);
                echo respuesta_json($e);
            } catch (Exception $ex) {
                error_log('[empleados] buscar ' . $codigo . ': ' . $ex->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos del empleado."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR (alta y edicion)
           --------------------------------------------------------------- */
        case "guardar":

            $codemp  = isset($_POST["codemp"]) ? trim($_POST["codemp"]) : '';
            $es_alta = !(ctype_digit($codemp) && (int)$codemp > 0);

            $nomemp = texto_o_null(isset($_POST["nomemp"]) ? $_POST["nomemp"] : '', 100);
            $apeemp = texto_o_null(isset($_POST["apeemp"]) ? $_POST["apeemp"] : '', 100);

            if ($nomemp === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nombre es obligatorio."));
                break;
            }

            if ($apeemp === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El apellido es obligatorio."));
                break;
            }

            /* cedulaemp es INT en la base. Se valida como digitos y se avisa
               si no entra: un valor mas grande que el maximo de un INT lo
               rechazaria el motor con un error de desbordamiento, que no
               dice nada util.

               Que la columna sea INT es deuda conocida: pierde los ceros de
               adelante y no admite documentos con letras. Esta anotado en el
               .sql. */
            $cedula_cruda = trim((string)(isset($_POST["cedulaemp"]) ? $_POST["cedulaemp"] : ''));
            $cedulaemp = null;

            if ($cedula_cruda !== '') {
                if (!ctype_digit($cedula_cruda)) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false,
                        "error" => "La cédula tiene que ser solo números, sin puntos ni guiones."));
                    break;
                }
                if (strlen(ltrim($cedula_cruda, '0')) > 9 || (float)$cedula_cruda > 2147483647) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false,
                        "error" => "Esa cédula tiene más dígitos de los que la base puede guardar."));
                    break;
                }
                $cedulaemp = (int)$cedula_cruda;
            }

            /* --------------------------------------------------------------
               EL LEGAJO

               Las siete columnas que conexion/rrhh.sql agrego a
               dbo.Empleados y que hasta el 2026-12-07 nadie escribia: el
               procedimiento no las conocia y el formulario no las tenia, asi
               que estaban todas en NULL. Sin fecha_ingreso, la pantalla de
               Licencias no puede calcular el saldo de vacaciones de nadie.

               Aca se controla solo la FORMA -que una fecha sea una fecha, que
               el texto entre en la columna-. Las reglas -que el egreso no sea
               anterior al ingreso, que la matricula no se repita, que el tipo
               de contrato este en la lista- viven en el procedimiento, que es
               el unico lugar por donde pasan todos los que escriben.

               Los dos cortes de largo son los de las columnas: VARCHAR(120)
               el mail, VARCHAR(30) la matricula y el telefono de emergencia,
               VARCHAR(100) el nombre. Cortar aca y no dejar que lo haga el
               motor: SQL Server trunca sin avisar en un INSERT y avisa con un
               error ilegible en otros casos, y ninguna de las dos cosas sirve.
               -------------------------------------------------------------- */
            $fecha_ingreso = fecha_o_null(isset($_POST["fecha_ingreso"]) ? $_POST["fecha_ingreso"] : '');
            $fecha_egreso  = fecha_o_null(isset($_POST["fecha_egreso"])  ? $_POST["fecha_egreso"]  : '');

            if ($fecha_ingreso === false || $fecha_egreso === false) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Alguna de las fechas del legajo no es una fecha valida."));
                break;
            }

            $legajo = array(
                "fecha_ingreso"         => $fecha_ingreso,
                "fecha_egreso"          => $fecha_egreso,
                "tipo_contrato"         => texto_o_null(isset($_POST["tipo_contrato"]) ? $_POST["tipo_contrato"] : '', 30),
                "matricula_profesional" => texto_o_null(isset($_POST["matricula_profesional"]) ? $_POST["matricula_profesional"] : '', 30),
                "email"                 => texto_o_null(isset($_POST["email"]) ? $_POST["email"] : '', 120),
                "emergencia_nombre"     => texto_o_null(isset($_POST["emergencia_nombre"]) ? $_POST["emergencia_nombre"] : '', 100),
                "emergencia_telefono"   => texto_o_null(isset($_POST["emergencia_telefono"]) ? $_POST["emergencia_telefono"] : '', 30));

            try {
                $r = $emp->guardar(
                        $codigo_usuario_sesion,
                        $es_alta ? null : (int)$codemp,
                        $nomemp,
                        $apeemp,
                        $cedulaemp,
                        entero_o_null(isset($_POST["codciu"]) ? $_POST["codciu"] : ''),
                        entero_o_null(isset($_POST["codcar"]) ? $_POST["codcar"] : ''),
                        texto_o_null(isset($_POST["telemp"]) ? $_POST["telemp"] : '', 20),
                        isset($_POST["activo"]) ? (int)!empty($_POST["activo"]) : 1,
                        $legajo);

                echo respuesta_json(array(
                    "success"  => true,
                    "codemp"   => is_array($r) && isset($r["codemp"]) ? (int)$r["codemp"] : null,
                    "nomemp"   => is_array($r) && isset($r["nomemp"]) ? $r["nomemp"] : null,
                    "era_alta" => $es_alta));
            } catch (Exception $ex) {
                error_log('[empleados] guardar ' . $codemp . ': ' . $ex->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($ex, "No se pudo guardar el empleado. No se guardó nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ELIMINAR = baja logica
           --------------------------------------------------------------- */
        case "eliminar":
            $codigo = isset($_POST["codemp"]) ? trim($_POST["codemp"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Empleado invalido."));
                break;
            }

            try {
                $emp->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $ex) {
                error_log('[empleados] eliminar ' . $codigo . ': ' . $ex->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($ex, "No se pudo dar de baja el empleado.")));
            }
            break;

        case "reactivar":
            $codigo = isset($_POST["codemp"]) ? trim($_POST["codemp"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Empleado invalido."));
                break;
            }

            try {
                $emp->reactivar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $ex) {
                error_log('[empleados] reactivar ' . $codigo . ': ' . $ex->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($ex, "No se pudo reactivar el empleado.")));
            }
            break;

        /* ---------------------------------------------------------------
           COMBOS Y CABECERAS
           --------------------------------------------------------------- */
        /* ---------------------------------------------------------------
           EL FILTRO DE LA GRILLA

           Por que aca y no en compartidos/funciones2.php?op=filtrar, que es
           el generico: ese caso le pega a CADA fila dos botones armados con
           $row["codusu"]. Los empleados no tienen codusu, asi que PHP
           escribia dos Warning por fila ANTES del JSON -y un JSON con texto
           adelante no se parsea: la grilla se queda en "Cargando..." para
           siempre, sin decir nada-. Y aunque no fallara, esas dos celdas de
           mas no existen en el <thead> de esta pantalla: DataTables mapea
           aaData por posicion y cortaria con "Requested unknown parameter".

           El SP que filtra es el mismo de siempre. Lo que cambia es que la
           fila sale CRUDA, con la misma forma que devuelve op=listar. Si
           algun dia se le agrega una columna a la grilla, va en los dos
           lados o en ninguno.

           El codigo de usuario sale de la SESION, nunca del POST: el filtro
           es de cada uno, y si viniera del formulario cualquiera podria
           escribirle el filtro a otro. */
        case "filtrar":
        case "borrar_filtro":
            header('Content-Type: application/json; charset=utf-8');

            require_once($_SERVER['DOCUMENT_ROOT'] . '/Veterinaria2/compartidos/Funciones1.php');
            $fn = new Funciones1();

            $tabla = isset($_POST["tabla"]) && trim($_POST["tabla"]) !== ''
                   ? trim($_POST["tabla"]) : 'EMPLEADOS';
            $campo = isset($_POST["nombrecampos"]) ? trim($_POST["nombrecampos"]) : '';

            $data = array();
            try {
                if ($op === "borrar_filtro") {
                    $filas = $fn->borrar($tabla, $campo, $codigo_usuario_sesion);
                } else {
                    $filas = $fn->filtrar(
                        $tabla,
                        $campo,
                        isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                        isset($_POST["valor"])  ? $_POST["valor"]  : '',
                        isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                        isset($_POST["orden"])  ? $_POST["orden"]  : 'asc',
                        isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                        $codigo_usuario_sesion,
                        (isset($_POST["fijado"]) && $_POST["fijado"] ? 1 : 0));
                }

                foreach ($filas as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }
                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[empleados] ' . $op . ': ' . $e->getMessage());
                http_response_code(500);

                /* 22018 / 22007 / 22003: filtrar una columna numerica o de
                   fecha por un texto que no lo es. Es el error mas comun del
                   filtro y merece un mensaje que se entienda. */
                $sqlstate = (string)$e->getCode();
                $esConversion = in_array($sqlstate, array('22018', '22007', '22003'), true)
                             || stripos($e->getMessage(), 'convert')   !== false
                             || stripos($e->getMessage(), 'convertir') !== false;

                echo respuesta_json(array("error" => $esConversion
                    ? "El valor que escribiste no sirve para esta columna. Revisa que sea del mismo tipo: numero, fecha o texto."
                    : "No se pudo aplicar el filtro."));
                break;
            }

            /* El MISMO draw que mando el cliente, con los dos nombres: una
               respuesta con draw menor al que espera DataTables se descarta
               en silencio y la tabla queda colgada. */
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

        case "combos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success"   => true,
                    "cargos"    => $emp->get_cargos(),
                    "ciudades"  => $emp->get_ciudades()));
            } catch (Exception $ex) {
                error_log('[empleados] combos: ' . $ex->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer los cargos y ciudades."));
            }
            break;

        case "cabeceras":
            header('Content-Type: application/json; charset=utf-8');
            $nomtab = isset($_REQUEST['nomtab']) ? trim($_REQUEST['nomtab']) : 'EMPLEADOS';
            try {
                echo respuesta_json($emp->get_cabeceras($nomtab));
            } catch (Exception $ex) {
                error_log('[empleados] cabeceras: ' . $ex->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudieron leer las cabeceras."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
