<?php
    /* =====================================================================
       CONTROLADOR DEL PLAN DE CUENTAS

       Mismas reglas que los demas modulos nuevos: el usuario sale de la
       SESION, lo que escribe exige POST y token CSRF, y un solo lugar
       decide si salio bien -el "success" del JSON-.

       LOS MENSAJES DE ERROR DEL PROCEDIMIENTO SE MUESTRAN TAL CUAL. Los
       THROW de dbo.GuardarCuenta estan escritos en castellano y para que
       los lea una persona ("Esta cuenta tiene subcuentas, asi que no puede
       ser imputable"). Taparlos con un "no se pudo guardar" generico seria
       perder justo la parte util. Lo que NO se muestra es el error crudo
       del motor: ese va al log.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/PlanCuentas.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    $pc     = new PlanCuentas();
    $codusu = (int)$_SESSION["codusu"];

    function respuesta_json($valor) {
        $json = json_encode($valor);
        if ($json === false) {
            return json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."));
        }
        return $json;
    }

    /* COMO SE RECONOCE UN THROW PROPIO.

       El numero del THROW (51001 en adelante) NO VIAJA en getMessage(): ahi solo va
       el SQLSTATE y el texto. Tampoco en getCode(), que devuelve el
       SQLSTATE ('42000'). El numero esta en errorInfo[1], y el texto limpio
       en errorInfo[2].

       La primera version de esto buscaba el numero con una expresion
       regular sobre getMessage() y NUNCA daba verdadero, asi que todos los
       mensajes escritos en castellano quedaban tapados por un "no se pudo
       guardar" generico. Medido: un asiento descuadrado contestaba "No se
       pudo grabar el asiento" en vez de "El asiento no cuadra".

       Fuera de ese rango es un error del motor -una clave repetida, una
       conversion- y ese no se le muestra al usuario: va al log. */
    function mensaje_de($e) {
        if (!($e instanceof PDOException) || !isset($e->errorInfo[1])) { return null; }

        $num = (int)$e->errorInfo[1];
        if ($num < 51000 || $num > 51999) { return null; }

        $texto = isset($e->errorInfo[2]) ? $e->errorInfo[2] : $e->getMessage();
        /* El driver antepone "[Microsoft][ODBC Driver 17...][SQL Server]".
           Lo util empieza despues del ultimo corchete. */
        $p = strrpos($texto, ']');
        $texto = $p === false ? trim($texto) : trim(substr($texto, $p + 1));

        return $texto !== '' ? $texto : null;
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

        case "listar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true,
                                          "cuentas" => $pc->get_arbol('SI')));
            } catch (Exception $e) {
                error_log('[plan_cuentas] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer el plan de cuentas."));
            }
            break;

        case "siguiente_codigo":
            header('Content-Type: application/json; charset=utf-8');
            $padre = isset($_GET["codigo_padre"]) ? trim($_GET["codigo_padre"]) : '';
            if (!ctype_digit($padre)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar la cuenta padre."));
                break;
            }
            try {
                $r = $pc->siguiente_codigo((int)$padre);
                echo respuesta_json(array("success" => true,
                                          "codigo"  => $r["codigo"],
                                          "error"   => $r["error"]));
            } catch (Exception $e) {
                error_log('[plan_cuentas] siguiente_codigo: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo calcular el codigo."));
            }
            break;

        case "guardar":

            $codigo_cuenta = isset($_POST["codigo_cuenta"]) ? trim($_POST["codigo_cuenta"]) : '';
            $codigo        = isset($_POST["codigo"])        ? trim($_POST["codigo"])        : '';
            $nombre        = isset($_POST["nombre"])        ? trim($_POST["nombre"])        : '';
            $codigo_padre  = isset($_POST["codigo_padre"])  ? trim($_POST["codigo_padre"])  : '';
            $imputable     = isset($_POST["imputable"])     ? strtoupper(trim($_POST["imputable"]))  : 'SI';
            $naturaleza    = isset($_POST["naturaleza"])    ? strtoupper(trim($_POST["naturaleza"])) : 'D';
            $descripcion   = isset($_POST["descripcion"])   ? trim($_POST["descripcion"])   : '';

            /* Estas cuatro se comprueban aca solo para dar un mensaje claro
               rapido. El procedimiento las vuelve a comprobar: es el que
               manda. */
            if ($codigo === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La cuenta necesita un codigo."));
                break;
            }
            if ($nombre === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La cuenta necesita un nombre."));
                break;
            }
            if (strlen($nombre) > 120) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nombre no puede pasar de 120 caracteres."));
                break;
            }
            if (!in_array($imputable, array('SI','NO'), true)
                || !in_array($naturaleza, array('D','A'), true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Imputable o naturaleza con un valor que no existe."));
                break;
            }

            try {
                $r = $pc->guardar($codigo_cuenta, $codigo, $nombre, $codigo_padre,
                                  $imputable, $naturaleza, $descripcion, $codusu);

                echo respuesta_json(array(
                    "success"       => true,
                    "era_alta"      => isset($r["era_alta"]) ? (int)$r["era_alta"] === 1 : false,
                    "codigo_cuenta" => isset($r["codigo_cuenta"]) ? (int)$r["codigo_cuenta"] : null));

            } catch (Exception $e) {
                $propio = mensaje_de($e);
                if ($propio !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $propio));
                    break;
                }
                error_log('[plan_cuentas] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo guardar la cuenta. No se guardo nada."));
            }
            break;

        case "eliminar":
        case "reactivar":

            $codigo_cuenta = isset($_POST["codigo_cuenta"]) ? trim($_POST["codigo_cuenta"]) : '';

            if (!ctype_digit($codigo_cuenta)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar la cuenta."));
                break;
            }

            try {
                $filas = ($op === "eliminar")
                       ? $pc->dar_de_baja((int)$codigo_cuenta, $codusu)
                       : $pc->reactivar((int)$codigo_cuenta, $codusu);

                if ($filas === 0) {
                    echo respuesta_json(array("success" => false,
                        "error" => $op === "eliminar"
                            ? "Esa cuenta no existe o ya estaba dada de baja."
                            : "Esa cuenta no existe o ya estaba activa."));
                    break;
                }

                echo respuesta_json(array("success" => true));

            } catch (Exception $e) {
                $propio = mensaje_de($e);
                if ($propio !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $propio));
                    break;
                }
                error_log('[plan_cuentas] ' . $op . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo cambiar la cuenta."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
