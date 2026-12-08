<?php
    /* =====================================================================
       CONTROLADOR DE NIVELES MERCADOLOGICOS

       Mismas reglas que el resto de los modulos nuevos: el usuario sale de
       la SESION -nunca del formulario-, lo que escribe exige POST y token
       CSRF, y un solo lugar decide si salio bien: el "success" del JSON.

       NO SE LLAMA niveles.php: ese nombre ya esta tomado por los Niveles de
       Aprobacion del circuito de compras.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/NivelesMercadologicos.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    $niv    = new NivelesMercadologicos();
    $codusu = $_SESSION["codusu"];

    function respuesta_json($valor) {
        $json = json_encode($valor);
        if ($json === false) {
            return json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."));
        }
        return $json;
    }

    /* Los THROW de los procedimientos traen el texto util envuelto en el
       preambulo del driver:

         SQLSTATE[42000]: ... [SQL Server]Falta elegir de que nivel depende este.

       Mostrar eso crudo al usuario es inservible. Esta funcion se queda con
       lo que va despues del ultimo ']' y solo para los errores que son
       nuestros -56000 en adelante-; cualquier otro se registra y al usuario
       le llega un mensaje generico, porque un error del motor puede filtrar
       nombres de tabla y de columna. */
    function mensaje_de($e) {
        $info = $e->errorInfo;
        /* El numero del THROW esta en errorInfo[1]. getCode() devuelve el
           SQLSTATE ('42000'), que es el mismo para todos. */
        if (is_array($info) && isset($info[1]) && (int)$info[1] >= 56000
            && (int)$info[1] <= 56999 && isset($info[2])) {
            $texto = $info[2];
            $corte = strrpos($texto, ']');
            if ($corte !== false) { $texto = substr($texto, $corte + 1); }
            return trim($texto);
        }
        return null;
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

        case "arbol":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $solo = (isset($_GET["solo_activos"]) && $_GET["solo_activos"] === '1') ? 1 : 0;
                echo respuesta_json(array("success" => true,
                                          "niveles" => $niv->get_arbol($solo)));
            } catch (Exception $e) {
                error_log('[niveles_merc] arbol: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer el arbol de niveles."));
            }
            break;

        case "mostrar":
            header('Content-Type: application/json; charset=utf-8');

            $nivel  = isset($_GET["nivel"])  ? trim($_GET["nivel"])  : '';
            $codigo = isset($_GET["codigo"]) ? trim($_GET["codigo"]) : '';

            if (!ctype_digit($nivel) || !ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar el nivel."));
                break;
            }

            try {
                $fila = $niv->get_uno((int)$nivel, (int)$codigo);
                if ($fila === null) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false,
                        "error" => "Ese nivel no existe."));
                    break;
                }
                echo respuesta_json(array("success" => true, "nivel" => $fila));
            } catch (Exception $e) {
                error_log('[niveles_merc] mostrar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer el nivel."));
            }
            break;

        case "guardar":

            $nivel  = isset($_POST["nivel"])  ? trim($_POST["nivel"])  : '';
            $codigo = isset($_POST["codigo"]) ? trim($_POST["codigo"]) : '';
            $nombre = isset($_POST["nombre"]) ? trim($_POST["nombre"]) : '';
            $padre  = isset($_POST["codigo_padre"]) ? trim($_POST["codigo_padre"]) : '';
            $esta   = isset($_POST["codesta"]) ? trim($_POST["codesta"]) : '';

            if (!ctype_digit($nivel) || (int)$nivel < 1 || (int)$nivel > 5) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Elegi de que nivel se trata."));
                break;
            }

            if ($nombre === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nivel necesita un nombre."));
                break;
            }

            /* 50 y no 200: las columnas nomfam, nomcat y companeras son
               varchar(50) en casi todas las tablas del sistema. Si fueran mas
               cortas, SQL Server corta SIN AVISAR y el usuario ve
               "guardado correctamente" con el nombre a la mitad. */
            if (mb_strlen($nombre) > 50) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nombre no puede pasar de 50 caracteres."));
                break;
            }

            try {
                $r = $niv->guardar($nivel, $codigo, $nombre, $padre, $esta, $codusu);

                echo respuesta_json(array(
                    "success"  => true,
                    "era_alta" => ($codigo === '' || (int)$codigo === 0),
                    "nivel"    => isset($r["nivel"])  ? (int)$r["nivel"]  : (int)$nivel,
                    "codigo"   => isset($r["codigo"]) ? (int)$r["codigo"] : null));

            } catch (PDOException $e) {
                $suyo = mensaje_de($e);
                if ($suyo !== null) {
                    /* Es una de nuestras reglas: el texto ya esta escrito
                       para que lo lea una persona. */
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $suyo));
                    break;
                }
                error_log('[niveles_merc] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo guardar. No se guardo nada."));
            }
            break;

        case "eliminar":

            $nivel   = isset($_POST["nivel"])  ? trim($_POST["nivel"])  : '';
            $codigo  = isset($_POST["codigo"]) ? trim($_POST["codigo"]) : '';
            $cascada = (isset($_POST["en_cascada"]) && $_POST["en_cascada"] === '1') ? 1 : 0;

            if (!ctype_digit($nivel) || !ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar el nivel."));
                break;
            }

            try {
                $r = $niv->dar_de_baja((int)$nivel, (int)$codigo, $codusu, $cascada);
                echo respuesta_json(array(
                    "success" => true,
                    "hijos"   => isset($r["hijos_dados_de_baja"])
                                 ? (int)$r["hijos_dados_de_baja"] : 0));

            } catch (PDOException $e) {
                $suyo = mensaje_de($e);
                if ($suyo !== null) {
                    http_response_code(400);
                    /* 56007 es "tiene hijos vivos". La pantalla lo usa para
                       ofrecer la baja en cascada en vez de solo quejarse. */
                    $info = $e->errorInfo;
                    echo respuesta_json(array(
                        "success"      => false,
                        "error"        => $suyo,
                        "tiene_hijos"  => (isset($info[1]) && (int)$info[1] === 56007)));
                    break;
                }
                error_log('[niveles_merc] eliminar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo dar de baja."));
            }
            break;

        case "reactivar":

            $nivel  = isset($_POST["nivel"])  ? trim($_POST["nivel"])  : '';
            $codigo = isset($_POST["codigo"]) ? trim($_POST["codigo"]) : '';

            if (!ctype_digit($nivel) || !ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar el nivel."));
                break;
            }

            try {
                $niv->reactivar((int)$nivel, (int)$codigo, $codusu);
                echo respuesta_json(array("success" => true));

            } catch (PDOException $e) {
                $suyo = mensaje_de($e);
                if ($suyo !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $suyo));
                    break;
                }
                error_log('[niveles_merc] reactivar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo reactivar."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
