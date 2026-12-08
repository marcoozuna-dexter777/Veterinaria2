<?php
    /* =====================================================================
       CONTROLADOR DE USUARIOS

       Mismos controles que controladores/clientes.php y recepciones.php:

       - el usuario sale de la SESION, nunca del POST. Antes el formulario
         mandaba codususe en un campo oculto, o sea que cualquiera podia
         cambiarlo desde el navegador y guardar en nombre de otro;
       - las operaciones que escriben exigen POST y token CSRF;
       - todo endpoint responde SIEMPRE un JSON con "success" explicito.
         Antes "guardar" y "eliminar" no respondian NADA: la pantalla no
         tenia como saber si habia salido bien, y mostraba que si aunque el
         procedimiento hubiera fallado;
       - respuesta_json() convierte a UTF-8 antes de serializar, porque
         json_encode() devuelve false ante un byte invalido.

       Y uno propio de este modulo: LA CONTRASENA NO SALE DE ACA. El caso
       "mostrar" devolvia $row["contraseña"] dentro del JSON, asi que la
       contrasena de cualquier usuario viajaba al navegador de cualquiera que
       abriera la pantalla de edicion.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Usuario.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $usuario = new Usuario();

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
       texto escrito para leerse ("Ya hay un usuario con ese nombre"). Esos
       pasan tal cual.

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

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "eliminar", "reactivar", "cambiar_contrasena",
                                    "cambiar_permiso");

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
                foreach ($usuario->get_usuario() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* No hay columnas de Editar ni de Eliminar: el usuario se
                       abre haciendo clic en su nombre y la baja esta adentro
                       del modal, como en Clientes.

                       Configurar SI queda, igual que en Roles: los permisos
                       son otra pantalla y no un campo del usuario, asi que no
                       tienen lugar adentro del modal de edicion.

                       DataTables mapea aaData POR POSICION: una celda de mas
                       revienta con "Requested unknown parameter", y una de
                       menos deja la fila corrida. Las celdas que salen de aca
                       tienen que ser exactamente tantas como <th> imprime
                       vistas/usuarios/index.php. */
                    $cod = isset($sub_array[0]) ? (int)$sub_array[0] : 0;

                    $sub_array[] = '<button type="button" onClick="permiso(' . $cod . ')" '
                        . 'class="btn btn-primary btn-icon waves-effect waves-light" '
                        . 'title="Permisos" aria-label="Permisos de este usuario">'
                        . '<i class="ri-settings-2-line"></i></button>';

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[usuarios] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de usuarios."));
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
           ABRIR UN USUARIO

           Antes era "mostrar" y devolvia la contrasena. Ahora se llama
           "buscar", como en los demas modulos, y no la devuelve.
           --------------------------------------------------------------- */
        case "buscar":
        case "mostrar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codusu"]) ? trim($_REQUEST["codusu"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar el usuario."));
                break;
            }

            try {
                $r = $usuario->get_usuario_x_id((int)$codigo);
                if ($r["usuario"] === null) {
                    echo respuesta_json(array("error" => "No se encontro el usuario."));
                    break;
                }
                $u = $r["usuario"];
                $u["roles_elegidos"] = array();
                foreach ($r["roles"] as $rol) { $u["roles_elegidos"][] = (int)$rol["codrol"]; }
                $u["dado_de_baja"] = !empty($u["fecha_baja"]);
                echo respuesta_json($u);
            } catch (Exception $e) {
                error_log('[usuarios] buscar ' . $codigo . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos del usuario."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR (alta y edicion)
           --------------------------------------------------------------- */
        case "guardar":

            $codusu = isset($_POST["codusu"]) ? trim($_POST["codusu"]) : '';
            $nomusu = isset($_POST["nomusu"]) ? trim($_POST["nomusu"]) : '';
            $es_alta = !(ctype_digit($codusu) && (int)$codusu > 0);

            if ($nomusu === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nombre de usuario es obligatorio."));
                break;
            }
            $nomusu = substr($nomusu, 0, 100);

            /* La contrasena en claro NO se guarda: se cifra aca y viaja
               cifrada al procedimiento. En una edicion puede venir vacia, y
               entonces no se toca la que ya tenia: cambiarle el apellido a
               alguien no tiene por que obligar a cambiarle la contrasena. */
            $pass = isset($_POST["contrasena"]) ? $_POST["contrasena"] : '';

            if ($es_alta && $pass === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Un usuario nuevo necesita una contraseña."));
                break;
            }

            if ($pass !== '' && strlen($pass) < 8) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La contraseña tiene que tener al menos 8 caracteres."));
                break;
            }

            $hash = $pass === '' ? null : $usuario->hash_de($pass);

            /* Los roles llegan como un arreglo de casillas marcadas. Se
               arma la lista "1,5006" que espera el procedimiento, dejando
               afuera cualquier cosa que no sea un numero. */
            $roles = array();
            if (isset($_POST["roles"]) && is_array($_POST["roles"])) {
                foreach ($_POST["roles"] as $r) {
                    $r = trim((string)$r);
                    if (ctype_digit($r) && (int)$r > 0) { $roles[] = (int)$r; }
                }
            }
            $roles = array_values(array_unique($roles));

            if (!$roles) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Elegí al menos un rol: un usuario sin rol no puede entrar al sistema."));
                break;
            }

            $es_veterinario = !empty($_POST["es_veterinario"]) ? 1 : 0;
            $matricula = isset($_POST["matricula"]) ? substr(trim($_POST["matricula"]), 0, 30) : '';

            if ($es_veterinario && $matricula === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Un veterinario necesita su número de matrícula: va impresa en las recetas."));
                break;
            }

            try {
                $r = $usuario->guardar(
                        $codigo_usuario_sesion,
                        $es_alta ? null : (int)$codusu,
                        $nomusu,
                        $hash,
                        entero_o_null(isset($_POST["codemp"]) ? $_POST["codemp"] : ''),
                        implode(',', $roles),
                        isset($_POST["activo"]) ? (int)!empty($_POST["activo"]) : 1,
                        $es_veterinario,
                        $matricula);

                echo respuesta_json(array(
                    "success"  => true,
                    "codusu"   => is_array($r) && isset($r["codusu"]) ? (int)$r["codusu"] : null,
                    "nomusu"   => is_array($r) && isset($r["nomusu"]) ? $r["nomusu"] : null,
                    "era_alta" => $es_alta
                ));
            } catch (Exception $e) {
                error_log('[usuarios] guardar ' . $codusu . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el usuario. No se guardó nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ELIMINAR = baja logica
           --------------------------------------------------------------- */
        case "eliminar":
            $codigo = isset($_POST["codusu"]) ? trim($_POST["codusu"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Usuario invalido."));
                break;
            }

            try {
                $usuario->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[usuarios] eliminar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar de baja el usuario.")));
            }
            break;

        case "reactivar":
            $codigo = isset($_POST["codusu"]) ? trim($_POST["codusu"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Usuario invalido."));
                break;
            }

            try {
                $usuario->reactivar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[usuarios] reactivar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo reactivar el usuario.")));
            }
            break;

        /* ---------------------------------------------------------------
           CAMBIAR LA CONTRASENA

           Cada uno puede cambiar la suya; cambiar la de otro necesita
           permiso, y eso lo controla el procedimiento. Aca solo se exige que
           quien cambia la SUYA escriba la actual: sin eso, cualquiera que se
           encuentre una sesion abierta se queda con la cuenta.
           --------------------------------------------------------------- */
        case "cambiar_contrasena":
            $codigo = isset($_POST["codusu"]) ? trim($_POST["codusu"]) : '';
            $nueva  = isset($_POST["nueva"]) ? $_POST["nueva"] : '';

            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Usuario invalido."));
                break;
            }

            if (strlen($nueva) < 8) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La contraseña nueva tiene que tener al menos 8 caracteres."));
                break;
            }

            if ((int)$codigo === (int)$codigo_usuario_sesion) {
                $actual = isset($_POST["actual"]) ? $_POST["actual"] : '';

                if ($actual === '') {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false,
                        "error" => "Escribí tu contraseña actual."));
                    break;
                }

                try {
                    if (!$usuario->contrasena_es_la_de($codigo_usuario_sesion, $actual)) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "La contraseña actual no es correcta."));
                        break;
                    }
                } catch (Exception $e) {
                    error_log('[usuarios] verificar contrasena actual: ' . $e->getMessage());
                    http_response_code(500);
                    echo respuesta_json(array("success" => false,
                        "error" => "No se pudo verificar tu contraseña actual."));
                    break;
                }
            }

            try {
                $usuario->cambiar_contrasena($codigo_usuario_sesion, (int)$codigo, $nueva);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[usuarios] cambiar_contrasena ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo cambiar la contraseña.")));
            }
            break;

        /* ---------------------------------------------------------------
           PERMISOS DE UN USUARIO

           Ademas de los que le da su rol. El individual gana sobre el del
           rol en los dos sentidos. La regla completa esta en
           conexion/permisos_usuario.sql; aca solo se leen y se escriben.
           --------------------------------------------------------------- */
        case "permisos":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codusu"]) ? trim($_REQUEST["codusu"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar el usuario."));
                break;
            }

            try {
                echo respuesta_json(array(
                    "success"  => true,
                    "permisos" => $usuario->get_permisos((int)$codigo)));
            } catch (Exception $e) {
                error_log('[usuarios] permisos ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudieron leer los permisos.")));
            }
            break;

        case "cambiar_permiso":
            $codigo    = isset($_POST["codusu"])    ? trim($_POST["codusu"])    : '';
            $codsubmod = isset($_POST["codsubmod"]) ? trim($_POST["codsubmod"]) : '';
            $nomper    = isset($_POST["nomper"])    ? trim($_POST["nomper"])    : '';
            $modo      = isset($_POST["modo"])      ? strtoupper(trim($_POST["modo"])) : '';

            if (!ctype_digit($codigo) || !ctype_digit($codsubmod)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar el usuario o la pantalla."));
                break;
            }

            /* La lista blanca esta tambien en el procedimiento. Aca se
               repite para no hacer el viaje a la base por algo que ya se
               sabe mal, y porque un valor raro tiene que dar un mensaje
               claro y no un error del motor. */
            if (!in_array($nomper, array('Ver', 'Guardar', 'Actualizar', 'Eliminar'), true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Ese tipo de permiso no existe."));
                break;
            }

            if (!in_array($modo, array('SI', 'NO', 'ROL'), true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Ese modo de permiso no existe."));
                break;
            }

            try {
                $r = $usuario->cambiar_permiso($codigo_usuario_sesion, (int)$codigo,
                                               (int)$codsubmod, $nomper, $modo);
                echo respuesta_json(array(
                    "success"    => true,
                    "modo"       => $modo,
                    "vale_ahora" => (is_array($r) && isset($r["vale_ahora"])) ? (int)$r["vale_ahora"] : null));
            } catch (Exception $e) {
                error_log('[usuarios] cambiar_permiso ' . $codigo . '/' . $codsubmod
                        . '/' . $nomper . ': ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo cambiar el permiso. No se cambio nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           COMBOS Y CABECERAS
           --------------------------------------------------------------- */
        case "combos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success"   => true,
                    "empleados" => $usuario->get_empleados(),
                    "roles"     => $usuario->get_roles()));
            } catch (Exception $e) {
                error_log('[usuarios] combos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer los empleados y roles."));
            }
            break;

        case "cabeceras":
            header('Content-Type: application/json; charset=utf-8');
            $nomtab = isset($_REQUEST['nomtab']) ? trim($_REQUEST['nomtab']) : 'USUARIOS';
            try {
                echo respuesta_json($usuario->get_cabeceras($nomtab));
            } catch (Exception $e) {
                error_log('[usuarios] cabeceras: ' . $e->getMessage());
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
