<?php

/* Arma la respuesta del filtro de productos con la MISMA forma que devuelve
   controladores/productos.php?op=listar: las columnas de datos, despues los
   dos botones y una celda vacia. Si las dos formas no coinciden, DataTables
   corta con "Requested unknown parameter" y la grilla queda en blanco. */
if (!function_exists('filas_de_productos')) {
    function filas_de_productos($datos) {
        $data = array();
        foreach ($datos as $row) {
            $sub = array();
            foreach ($row as $campo => $valor) { $sub[] = $valor; }

            /* ACA SE AGREGABAN TRES CELDAS: el lapiz, el tacho y una vacia.
               Eran justo una mas que las dos que agregaba op=listar, y de ahi
               salia la diferencia de 51 contra 50 columnas que hacia que al
               filtrar las filas quedaran corridas.

               Los botones se fueron de las dos puntas: Productos usa el mismo
               patron que el resto del sistema -el producto se abre haciendo
               clic en su codigo-. Ahora las dos formas devuelven las 48
               columnas de datos y nada mas. */
            $data[] = $sub;
        }
        $total = count($data);
        return array(
            "draw" => numero_de_peticion(), "recordsTotal" => $total, "recordsFiltered" => $total,
            "sEcho" => numero_de_peticion(), "iTotalRecords" => $total,
            "iTotalDisplayRecords" => $total, "aaData" => $data);
    }
}

/* -------------------------------------------------------------------------
   EL NUMERO DE PETICION

   DataTables numera cada peticion y al recibir la respuesta hace

       if (draw * 1 < settings.iDraw) return;

   o sea que DESCARTA EN SILENCIO cualquier respuesta cuyo numero sea menor
   que el que espera, y ni siquiera saca el "Procesando...".

   Todos los filtrarN/borrarN de este archivo devolvian "sEcho" => 1 FIJO. La
   carga inicial de la tabla es la 1, asi que funcionaba; pero cualquier
   filtro posterior ya va por la 2 o la 3, y la respuesta se descartaba
   entera. El sintoma era el filtro colgado en "Procesando..." para siempre.
   ------------------------------------------------------------------------- */
if (!function_exists('numero_de_peticion')) {
    function numero_de_peticion() {
        if (isset($_POST["draw"]))  { return intval($_POST["draw"]); }
        if (isset($_GET["draw"]))   { return intval($_GET["draw"]); }
        if (isset($_POST["sEcho"])) { return intval($_POST["sEcho"]); }
        if (isset($_GET["sEcho"]))  { return intval($_GET["sEcho"]); }
        return 1;
    }
}

$confirmacion;
ini_set('display_errors', 1);
ini_set('display_startup_errors', 1);
error_reporting(E_ALL);
ini_set('log_errors', 1);
/* La ruta que habia aca era '/path/to/php-error.log', el ejemplo de la
   documentacion: en Windows no existe, asi que error_log() escribia en la
   nada y ningun detalle tecnico quedaba registrado. Sin la linea, PHP usa el
   log de Apache, que en XAMPP es xampp\apache\logs\error.log. */
require_once("../conexion/conexion.php");
require_once($_SERVER['DOCUMENT_ROOT'] . '/Veterinaria2/compartidos/Funciones1.php');
$funciones = new Funciones1();

/* =========================================================================
   USUARIO DE LA SESION, PARA LOS FILTROS

   Los filtros pasaron a ser de cada usuario. El codigo sale de $_SESSION y
   NUNCA del POST: si viniera del formulario, cualquiera podria mandar el
   codigo de otro y escribirle o leerle el filtro. Es el mismo criterio que
   se aplico en controladores/compras.php cuando se sacaron los hidden con el
   id de usuario.

   Solo lo exigen las operaciones de filtro. El resto de este archivo queda
   como estaba: hay 19 modulos colgando de aca y no es el momento de
   cambiarles el comportamiento a todos. */
function usuario_de_sesion() {
    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }
    return (int)$_SESSION["codusu"];
}

/* Los procedimientos ahora hacen THROW cuando algo falla -antes devolvian un
   conjunto de resultados con las columnas del error, que se insertaba en la
   tabla de resultados y reventaba con otro error distinto-. Aca se atrapa y
   se devuelve JSON, que es lo que el navegador espera: asi Filtro.js lo
   reconoce y muestra el aviso en vez de recibir un fatal de PHP en crudo.

   El detalle tecnico va al log del servidor, no a la pantalla. */
function responder_filtro($datos) {
    $data = array();
    foreach ($datos as $row) {
        $celdas = array_values($row);

        /* Los textos vienen de SQL Server en Windows-1252 y la pagina es
           UTF-8. json_encode() DEVUELVE false ante un solo byte invalido, y
           entonces esta respuesta sale vacia: el filtro se queda en
           "Procesando..." sin decir por que. Es la misma conversion que hacen
           los modelos antes de devolver una fila. */
        foreach ($celdas as $i => $v) {
            if (is_string($v) && function_exists('mb_check_encoding')
                && !mb_check_encoding($v, 'UTF-8')) {
                $celdas[$i] = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
        }

        /* =================================================================
           LA CELDA DE SELECCION  -  ESTO ES LO QUE FALTABA

           Cuando se le agrego a las grillas la primera columna con el
           checkbox, se toco el listar de cada controlador -que hace este
           mismo array_unshift- y el <thead> de cada vista, pero NO se toco
           esta funcion, que es la que contesta el filtro.

           Resultado: el <thead> declara 1 + N columnas y el filtro devolvia
           N celdas. DataTables mapea aaData POR POSICION, asi que la ultima
           columna se quedaba sin dato y cortaba con "Requested unknown
           parameter": la tabla quedaba vacia o colgada apenas se filtraba,
           aunque el listado normal se viera bien.

           El listado y el filtro tienen que devolver la MISMA forma de fila.
           Si algun dia se agrega otra columna armada por el servidor, va en
           los dos lados o en ninguno.
           ================================================================= */
        $cod_sel = isset($celdas[0]) ? htmlspecialchars($celdas[0], ENT_QUOTES, 'UTF-8') : '';
        array_unshift($celdas,
            '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

        $data[] = $celdas;
    }

    /* El numero de peticion, con los dos nombres. Ver numero_de_peticion():
       una respuesta con un numero menor al que espera DataTables se descarta
       en silencio. Antes aca solo miraba $_POST["draw"] y caia en 1. */
    $total = count($data);
    echo json_encode(array(
        "draw"                 => numero_de_peticion(),
        "sEcho"                => numero_de_peticion(),
        "recordsTotal"         => $total,
        "recordsFiltered"      => $total,
        "iTotalRecords"        => $total,
        "iTotalDisplayRecords" => $total,
        "aaData"               => $data));
}

function error_filtro($e) {
    error_log('[filtro] ' . $e->getMessage());
    header('Content-Type: application/json; charset=utf-8');
    http_response_code(500);

    /* "conversion" o "convert": es el caso tipico, filtrar una columna
       numerica o de fecha por un texto que no lo es. Merece un mensaje que
       le sirva a quien lo lee, no el texto del driver. */
    /* Se mira el SQLSTATE y no el texto: el texto viene en el idioma de la
       instancia de SQL Server -aca en espanol, "Error al convertir..."- asi
       que buscar palabras en ingles no encontraba nada y todos los errores
       terminaban con el mensaje generico. El codigo es siempre el mismo.

         22018 - valor no valido para el tipo de la columna
         22007 - formato de fecha invalido
         22003 - numero fuera de rango
       Se deja igual la busqueda por texto, en los dos idiomas, por si el
       driver no propaga el SQLSTATE. */
    $m      = $e->getMessage();
    $codigo = (string)$e->getCode();

    $esConversion = in_array($codigo, array('22018', '22007', '22003'), true)
                 || stripos($m, 'convert')   !== false
                 || stripos($m, 'convertir') !== false
                 || stripos($m, 'conversi')  !== false;

    $usuario = $esConversion
        ? 'El valor que escribiste no sirve para esta columna. Revisa que sea del mismo tipo: numero, fecha o texto.'
        : 'No se pudo aplicar el filtro.';

    echo json_encode(array("error" => $usuario));
}

switch ($_GET["op"]) {
    case "filtrar":
         if (isset($_POST["tabla"]) || isset($_POST["nombrecampos"]) || isset($_POST["filtro"]) || isset($_POST["valor"]) || isset($_POST["valor2"]) || isset($_POST["orden"]) || isset($_POST["tipo"]))
        {
        $datos = $funciones->filtrar($_POST["tabla"], $_POST["nombrecampos"], $_POST["filtro"], $_POST["valor"], $_POST["valor2"], $_POST["orden"], $_POST["tipo"]);
        $data = Array();
            foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
$sub_array[] = '<button type="button" onClick="editar('.$row["codusu"].')" id="'.$row["codusu"].'" class="btn btn-warning btn-icon waves-effect waves-light"><i class="ri-edit-2-line"></i></button>';
            $sub_array[] = '<button type="button" onClick="eliminar('.$row["codusu"].')" id="'.$row["codusu"].'" class="btn btn-danger btn-icon waves-effect waves-light"><i class="ri-delete-bin-5-line"></i></button>';
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
 
        }
        break;


    case "borrar":
        if (isset($_POST["tabla1"]) || isset($_POST["nombrecampos1"]))
        {
        $datos = $funciones->borrar($_POST["tabla1"],$_POST["nombrecampos1"]);
        $data = Array();
             foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
$sub_array[] = '<button type="button" onClick="editar('.$row["codusu"].')" id="'.$row["codusu"].'" class="btn btn-warning btn-icon waves-effect waves-light"><i class="ri-edit-2-line"></i></button>';
            $sub_array[] = '<button type="button" onClick="eliminar('.$row["codusu"].')" id="'.$row["codusu"].'" class="btn btn-danger btn-icon waves-effect waves-light"><i class="ri-delete-bin-5-line"></i></button>';
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
}
        break;
        
         case "mostrar_filtro":
        header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["codigotabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        /* Antes, si la columna no tenia filtro guardado, este case no
           imprimia NADA: el foreach no entraba y el json_encode quedaba
           adentro del if. El navegador recibia una respuesta vacia y no podia
           distinguir "sin filtro" de "fallo la consulta".

           El procedimiento devuelve siempre una fila, y aca siempre se
           responde JSON. */
        try {
            $datos = $funciones->mostrar_filtro($_POST["codigotabla"], $_POST["nombrecampos"], usuario_de_sesion());
            echo json_encode(count($datos) > 0 ? $datos[0] : new stdClass());
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;

         case "filtrar1":
         if (isset($_POST["tabla"]) || isset($_POST["nombrecampos"]) || isset($_POST["filtro"]) || isset($_POST["valor"]) || isset($_POST["valor2"]) || isset($_POST["orden"]) || isset($_POST["tipo"]))
        {
        $datos = $funciones->filtrar($_POST["tabla"], $_POST["nombrecampos"], $_POST["filtro"], $_POST["valor"], $_POST["valor2"], $_POST["orden"], $_POST["tipo"]);
        $data = Array();
        foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
$sub_array[] = '<button type="button" onClick="editar('.$row["codrol"].')" id="'.$row["codrol"].'" class="btn btn-warning btn-icon waves-effect waves-light"><i class="ri-edit-2-line"></i></button>';
            $sub_array[] = '<button type="button" onClick="eliminar('.$row["codrol"].')" id="'.$row["codrol"].'" class="btn btn-danger btn-icon waves-effect waves-light"><i class="ri-delete-bin-5-line"></i></button>';
            $sub_array[] = '<button type="button" onClick="permiso('.$row["codrol"].')" id="'.$row["codrol"].'" class="btn btn-primary btn-icon waves-effect waves-light"><i class="ri-settings-2-line"></i></button>';
             
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
 
        }
        break;  

          case "borrar1":
        if (isset($_POST["tabla1"]) || isset($_POST["nombrecampos1"]))
        {
        $datos = $funciones->borrar($_POST["tabla1"],$_POST["nombrecampos1"]);
        $data = Array();
        foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
$sub_array[] = '<button type="button" onClick="editar('.$row["codrol"].')" id="'.$row["codrol"].'" class="btn btn-warning btn-icon waves-effect waves-light"><i class="ri-edit-2-line"></i></button>';
            $sub_array[] = '<button type="button" onClick="eliminar('.$row["codrol"].')" id="'.$row["codrol"].'" class="btn btn-danger btn-icon waves-effect waves-light"><i class="ri-delete-bin-5-line"></i></button>';
            $sub_array[] = '<button type="button" onClick="permiso('.$row["codrol"].')" id="'.$row["codrol"].'" class="btn btn-primary btn-icon waves-effect waves-light"><i class="ri-settings-2-line"></i></button>';
              
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
}
        break;
        
        
                   case "modulos":
         if (isset($_POST["tabla"]))
        {
        $datos = $funciones->modulos($_POST["tabla"]);
        $data = Array();
     foreach($datos as $row){
                $sub_array = array();
                $sub_array[] = $row["nomcampver"];
                /* Solo habilitar() / deshabilitar(). Se saco el segundo
                   llamado, actualizarContenido(nomtab), que iba pegado.

                   Ese pedia ../html/cabeceras.php, un archivo que arma la
                   tabla POR SU CUENTA -con su propia conexion, sus columnas
                   Editar y Eliminar, y sin la columna de seleccion- y la
                   metia dentro de #contenedorTabla pisando la grilla buena.
                   Ademas cabeceras.php llama a conexion_sqlsrv() sin cargar
                   conexion.php, asi que ni siquiera llegaba a hacerlo: moria
                   con un fatal. En el error.log estan todos los intentos:

                       Uncaught Error: Call to undefined function
                       conexion_sqlsrv() in ...\vistas\html\cabeceras.php:9

                   Ahora, cuando el cambio sale bien, modulos.js recarga la
                   pagina entera. Es mas simple y es lo correcto: el <thead>,
                   la grilla y el filtro se rearman todos desde PHP con la
                   configuracion nueva, en vez de parcharse a mano cada uno. */
                if ($row["estado"]=="SI"){
                    $sub_array[] = '<button type="button" onClick="deshabilitar('.$row["codcamp"].');" class="btn btn-success btn-label btn-sm"><i class="ri-check-double-line label-icon align-middle fs-16 me-2"></i>'.$row["estado"].'</button>';
                }else{
                    $sub_array[] = '<button type="button" onClick="habilitar('.$row["codcamp"].');" class="btn btn-danger btn-label btn-sm"><i class="ri-close-circle-line label-icon align-middle fs-16 me-2"></i> '.$row["estado"].'</button>';
                }
                $data[] = $sub_array; 
            }
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
 
        }
        break; 


        /* -----------------------------------------------------------------
           MOSTRAR U OCULTAR UNA COLUMNA DE LA GRILLA

           Los dos casos llamaban al metodo y hacian break SIN IMPRIMIR NADA.
           Con una respuesta vacia el navegador no tiene forma de saber si el
           cambio se aplico, asi que recargaba la grilla a ciegas; y cuando el
           metodo tiraba el fatal que tenia -ver Funciones1- lo que llegaba era
           HTML de error, que tampoco se miraba.

           Ahora contestan JSON, que es lo que modulos.js espera para recien
           entonces recargar la pagina.
           ----------------------------------------------------------------- */
        case "habilitar":
        case "deshabilitar":
            header('Content-Type: application/json; charset=utf-8');
            usuario_de_sesion();   /* cambia la configuracion: no sin sesion */

            /* Este archivo hace switch ($_GET["op"]) directo, sin guardarlo en
               una variable, asi que aca se lo lee de nuevo para saber cual de
               los dos casos entro. */
            $que_hacer = isset($_GET["op"]) ? $_GET["op"] : '';

            if (!isset($_POST["codcamp"]) || !is_numeric($_POST["codcamp"])) {
                http_response_code(400);
                echo json_encode(array("success" => false, "error" => "Campo invalido."));
                break;
            }

            try {
                $filas = ($que_hacer === "habilitar")
                    ? $funciones->update_campos_habilitar((int)$_POST["codcamp"])
                    : $funciones->update_campos_deshabilitar((int)$_POST["codcamp"]);

                if ($filas === 0) {
                    http_response_code(404);
                    echo json_encode(array("success" => false,
                        "error" => "Ese campo ya no existe en la configuracion."));
                    break;
                }

                echo json_encode(array("success" => true,
                    "estado" => ($que_hacer === "habilitar") ? 'SI' : 'NO'));

            } catch (Exception $e) {
                error_log('[campos] ' . $que_hacer . ' ' . $_POST["codcamp"] . ': ' . $e->getMessage());
                http_response_code(500);
                echo json_encode(array("success" => false,
                    "error" => "No se pudo cambiar el campo."));
            }
            break;
        
        
        
        case "listar_campos":
    $tableName = $_POST['tableName']; // Supongamos que pasamos el nombre de la tabla por POST
    $datos = $usuario->get_campos($tableName);
    $data = array();
    foreach ($datos as $row) {
        $sub_array = array();
        foreach ($row as $campo => $valor) {
            $sub_array[] = $valor;
        }
        $data[] = $sub_array;
    }
    $results = array(
        "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
        "iTotalRecords" => count($data),
        "iTotalDisplayRecords" => count($data),
        "aaData" => $data
    );
    echo json_encode($results);
    break;

     case "modulos_sub":
         /* Leer el mapa de permisos de un rol tampoco es publico: dice que
            pantallas existen y quien puede que cosa en cada una, que es
            justo el plano que necesita alguien para elegir por donde
            entrar. */
         usuario_de_sesion();
         if (isset($_POST["rol"]))
        {
        $datos = $funciones->modulos_sub($_POST["rol"]);

        /* EL BOTON MANDA (codsubmod, codper), NO el codperrol.

           Antes mandaba el codperrol, el id de la fila de PermisosRoles. Eso
           solo sirve cuando la fila YA existe, y era la razon por la que a un
           rol nuevo no se le podia dar ningun permiso: sin fila no habia id,
           y la pantalla ni siquiera listaba la pantalla.

           Con el submodulo y el permiso, el servidor crea la fila en el
           primer clic. El rol lo agrega el JS, que es el que sabe cual tiene
           abierto. */
        $boton = function ($rowSubmod, $codper, $estado) {
            $prendido = ($estado === 'SI');
            $op       = $prendido ? 'deshabilitar_sub' : 'habilitar_sub';
            $clase    = $prendido ? 'btn-success' : 'btn-danger';
            $icono    = $prendido ? 'ri-check-double-line' : 'ri-close-circle-line';
            $texto    = $prendido ? 'SI' : 'NO';

            /* Sin codper no hay con que crear la fila: el permiso no existe
               en dbo.Permisos. Se muestra el estado y no se deja tocar, en
               vez de poner un boton que no puede funcionar. */
            if ($codper === null || $codper === '') {
                return '<span class="badge bg-light text-dark">' . $texto . '</span>';
            }

            return '<button type="button" onClick="' . $op . '('
                 . (int)$rowSubmod . ',' . (int)$codper . ')"'
                 . ' class="btn ' . $clase . ' btn-label btn-sm">'
                 . '<i class="' . $icono . ' label-icon align-middle fs-16 me-2"></i>'
                 . $texto . '</button>';
        };

        $data = Array();
        foreach($datos as $row){
            $sub_array = array();
            $sub_array[] = $row["Modulo"];
            $sub_array[] = $row["Submodulo"];

            foreach (array('Ver', 'Guardar', 'Actualizar', 'Eliminar') as $accion) {
                $sub_array[] = $boton(
                    $row["Codsubmod"],
                    isset($row["Codper_" . $accion]) ? $row["Codper_" . $accion] : null,
                    isset($row[$accion]) ? $row[$accion] : 'NO');
            }

            $data[] = $sub_array;
        }
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
 
        }
        break;         

/* -----------------------------------------------------------------
           DAR Y QUITAR UN PERMISO A UN ROL

           COMO ESTABA: los dos casos llamaban al metodo y hacian break, sin
           mirar la sesion, sin token y sin contestar nada.

           Sin mirar la sesion quiere decir que cualquiera -sin haber entrado
           al sistema- podia mandar

               POST compartidos/funciones2.php?op=habilitar_sub
               codperrol=<numero>

           y darle a un rol el permiso que quisiera. Los codperrol son
           correlativos, asi que no hay nada que adivinar: se prueban de a
           uno. Es el agujero mas grande de todo el sistema, porque con el se
           consiguen todos los demas permisos.

           Sin token quiere decir que ademas alcanzaba con que un
           administrador con la sesion abierta visitara una pagina ajena.

           Y sin contestar nada, la pantalla recargaba la tabla a ciegas: si
           el cambio fallaba, se veia igual que si hubiera salido bien.

           Ahora: sesion, token, y JSON con "success". Mismo criterio que
           usan los casos habilitar/deshabilitar de los campos, mas arriba.
           ----------------------------------------------------------------- */
        case "habilitar_sub":
        case "deshabilitar_sub":
            header('Content-Type: application/json; charset=utf-8');
            usuario_de_sesion();

            $que_hacer_sub = isset($_GET["op"]) ? $_GET["op"] : '';

            if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
                http_response_code(405);
                echo json_encode(array("success" => false, "error" => "Metodo no permitido."));
                break;
            }

            if (!isset($_SESSION["csrf"]) || !isset($_POST["csrf"])
                || !hash_equals($_SESSION["csrf"], $_POST["csrf"])) {
                http_response_code(403);
                echo json_encode(array("success" => false,
                    "error" => "Tu sesion no es valida. Recarga la pagina y volve a intentar."));
                break;
            }

            /* DOS FORMAS, a proposito.

               La nueva -rol + submodulo + permiso- es la que manda la
               pantalla de permisos de roles, y es la unica que puede CREAR
               la fila: un rol nuevo no tiene ninguna, asi que no hay
               codperrol que mandar.

               La vieja -codperrol- se deja andando por si algo mas la usa.
               Las dos terminan en el mismo estado. */
            $estado_nuevo = ($que_hacer_sub === "habilitar_sub") ? 'SI' : 'NO';

            $tiene_trio = isset($_POST["rol"]) && isset($_POST["codsubmod"]) && isset($_POST["codper"])
                       && ctype_digit((string)$_POST["rol"])
                       && ctype_digit((string)$_POST["codsubmod"])
                       && ctype_digit((string)$_POST["codper"]);

            if (!$tiene_trio
                && (!isset($_POST["codperrol"]) || !ctype_digit((string)$_POST["codperrol"]))) {
                http_response_code(400);
                echo json_encode(array("success" => false, "error" => "Permiso invalido."));
                break;
            }

            if ($tiene_trio) {
                try {
                    $funciones->set_permiso_rol(
                        (int)$_POST["rol"], (int)$_POST["codsubmod"],
                        (int)$_POST["codper"], $estado_nuevo);
                    echo json_encode(array("success" => true));
                } catch (Exception $e) {
                    error_log('[permisos rol] set_permiso_rol: ' . $e->getMessage());
                    http_response_code(500);
                    echo json_encode(array("success" => false,
                        "error" => "No se pudo cambiar el permiso."));
                }
                break;
            }

            try {
                if ($que_hacer_sub === "habilitar_sub") {
                    $funciones->update_subcampos_habilitar((int)$_POST["codperrol"]);
                } else {
                    $funciones->update_subcampos_deshabilitar((int)$_POST["codperrol"]);
                }
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[permisos rol] ' . $que_hacer_sub . ' ' . $_POST["codperrol"]
                        . ': ' . $e->getMessage());
                http_response_code(500);
                echo json_encode(array("success" => false,
                    "error" => "No se pudo cambiar el permiso."));
            }
            break;
        
         case "filtrar3":
         if (isset($_POST["tabla"]) || isset($_POST["nombrecampos"]) || isset($_POST["filtro"]) || isset($_POST["valor"]) || isset($_POST["valor2"]) || isset($_POST["orden"]) || isset($_POST["tipo"]))
        {
        $datos = $funciones->filtrar($_POST["tabla"], $_POST["nombrecampos"], $_POST["filtro"], $_POST["valor"], $_POST["valor2"], $_POST["orden"], $_POST["tipo"]);
        $data = Array();
            foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* Aca iban dos $sub_array[] con los botones Editar y Eliminar, y a veces
       un tercero vacio. Se sacaron: las grillas ya no tienen esas columnas
       -se abre un registro desde el enlace del codigo y se borra desde el
       boton del formulario- asi que el filtro devolvia dos o tres celdas de
       mas y DataTables cortaba con "Requested unknown parameter".

       Ademas estaban armados con el $row de UN modulo concreto, asi que este
       endpoint solo servia para ese. Sin las celdas son genericos de verdad:
       devuelven las columnas que pidio el filtro y nada mas. */
              
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
 
        }
        break;


    case "borrar3":
        if (isset($_POST["tabla1"]) || isset($_POST["nombrecampos1"]))
        {
        $datos = $funciones->borrar($_POST["tabla1"],$_POST["nombrecampos1"]);
        $data = Array();
             foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* Aca iban dos $sub_array[] con los botones Editar y Eliminar, y a veces
       un tercero vacio. Se sacaron: las grillas ya no tienen esas columnas
       -se abre un registro desde el enlace del codigo y se borra desde el
       boton del formulario- asi que el filtro devolvia dos o tres celdas de
       mas y DataTables cortaba con "Requested unknown parameter".

       Ademas estaban armados con el $row de UN modulo concreto, asi que este
       endpoint solo servia para ese. Sin las celdas son genericos de verdad:
       devuelven las columnas que pidio el filtro y nada mas. */
              
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
}
        break;   
        
        
     
    /* ---------------------------------------------------------------------
       FILTRO DE PRODUCTOS - su propio par

       productos apuntaba a filtrar7/borrar7, que comparte con lotes y (por un
       numero equivocado) con almacenes. Esos dos ya no llevan columnas Editar
       ni Eliminar; productos todavia si, porque no esta migrado. Un endpoint
       no puede devolver dos formas distintas de fila, asi que productos tiene
       el suyo.

       Ademas, el filtrar7 original armaba los botones con $row["Codigo_lote"]:
       en una fila de productos esa clave no existe, o sea que el filtro de
       productos ya venia roto de antes -tiraba warning y generaba
       onClick="editar()"-. Aca se usa la clave que corresponde.
       --------------------------------------------------------------------- */
    case "filtrar_productos":
        if (isset($_POST["tabla"]) || isset($_POST["nombrecampos"]) || isset($_POST["filtro"])
            || isset($_POST["valor"]) || isset($_POST["valor2"]) || isset($_POST["orden"]) || isset($_POST["tipo"]))
        {
            $datos = $funciones->filtrar($_POST["tabla"], $_POST["nombrecampos"], $_POST["filtro"],
                                         $_POST["valor"], $_POST["valor2"], $_POST["orden"], $_POST["tipo"]);
            echo json_encode(filas_de_productos($datos));
        }
        break;

    case "borrar_productos":
        if (isset($_POST["tabla1"]) || isset($_POST["nombrecampos1"]))
        {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"]);
            echo json_encode(filas_de_productos($datos));
        }
        break;

    case "filtrar2":
     header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO
           de los siete campos para entrar. Si faltaba cualquier otro, el
           acceso a $_POST tiraba warning y el procedimiento recibia basura.
           Van con isset() sobre los que de verdad hacen falta, y los
           opcionales se resuelven con un valor por defecto. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'desc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


    case "borrar2":
    header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;   
        
        
        
         case "filtrar4":
         if (isset($_POST["tabla"]) || isset($_POST["nombrecampos"]) || isset($_POST["filtro"]) || isset($_POST["valor"]) || isset($_POST["valor2"]) || isset($_POST["orden"]) || isset($_POST["tipo"]))
        {
        $datos = $funciones->filtrar($_POST["tabla"], $_POST["nombrecampos"], $_POST["filtro"], $_POST["valor"], $_POST["valor2"], $_POST["orden"], $_POST["tipo"]);
        $data = Array();
            foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* Aca iban dos $sub_array[] con los botones Editar y Eliminar, y a veces
       un tercero vacio. Se sacaron: las grillas ya no tienen esas columnas
       -se abre un registro desde el enlace del codigo y se borra desde el
       boton del formulario- asi que el filtro devolvia dos o tres celdas de
       mas y DataTables cortaba con "Requested unknown parameter".

       Ademas estaban armados con el $row de UN modulo concreto, asi que este
       endpoint solo servia para ese. Sin las celdas son genericos de verdad:
       devuelven las columnas que pidio el filtro y nada mas. */
              
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
 
        }
        break;


    case "borrar4":
        if (isset($_POST["tabla1"]) || isset($_POST["nombrecampos1"]))
        {
        $datos = $funciones->borrar($_POST["tabla1"],$_POST["nombrecampos1"]);
        $data = Array();
             foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* Aca iban dos $sub_array[] con los botones Editar y Eliminar, y a veces
       un tercero vacio. Se sacaron: las grillas ya no tienen esas columnas
       -se abre un registro desde el enlace del codigo y se borra desde el
       boton del formulario- asi que el filtro devolvia dos o tres celdas de
       mas y DataTables cortaba con "Requested unknown parameter".

       Ademas estaban armados con el $row de UN modulo concreto, asi que este
       endpoint solo servia para ese. Sin las celdas son genericos de verdad:
       devuelven las columnas que pidio el filtro y nada mas. */
              
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
}
        break;         
        
        
         case "filtrar5":
         if (isset($_POST["tabla"]) || isset($_POST["nombrecampos"]) || isset($_POST["filtro"]) || isset($_POST["valor"]) || isset($_POST["valor2"]) || isset($_POST["orden"]) || isset($_POST["tipo"]))
        {
        $datos = $funciones->filtrar($_POST["tabla"], $_POST["nombrecampos"], $_POST["filtro"], $_POST["valor"], $_POST["valor2"], $_POST["orden"], $_POST["tipo"]);
        $data = Array();
            foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* Aca iban dos $sub_array[] con los botones Editar y Eliminar, y a veces
       un tercero vacio. Se sacaron: las grillas ya no tienen esas columnas
       -se abre un registro desde el enlace del codigo y se borra desde el
       boton del formulario- asi que el filtro devolvia dos o tres celdas de
       mas y DataTables cortaba con "Requested unknown parameter".

       Ademas estaban armados con el $row de UN modulo concreto, asi que este
       endpoint solo servia para ese. Sin las celdas son genericos de verdad:
       devuelven las columnas que pidio el filtro y nada mas. */
              
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
 
        }
        break;


    case "borrar5":
        if (isset($_POST["tabla1"]) || isset($_POST["nombrecampos1"]))
        {
        $datos = $funciones->borrar($_POST["tabla1"],$_POST["nombrecampos1"]);
        $data = Array();
             foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* Aca iban dos $sub_array[] con los botones Editar y Eliminar, y a veces
       un tercero vacio. Se sacaron: las grillas ya no tienen esas columnas
       -se abre un registro desde el enlace del codigo y se borra desde el
       boton del formulario- asi que el filtro devolvia dos o tres celdas de
       mas y DataTables cortaba con "Requested unknown parameter".

       Ademas estaban armados con el $row de UN modulo concreto, asi que este
       endpoint solo servia para ese. Sin las celdas son genericos de verdad:
       devuelven las columnas que pidio el filtro y nada mas. */
              
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}
        $results = array(
            "draw" => numero_de_peticion(), "sEcho" => numero_de_peticion(),
            "iTotalRecords" => count($data),
            "iTotalDisplayRecords" => count($data),
            "aaData" => $data);
        echo json_encode($results);
}
        break; 
        
        
        
        
                /* -------------------------------------------------------------
                   PROVEEDORES

                   filtrar6 / borrar6 los usa SOLO Proveedores: lo comprobe
                   contra los once filtro_*.js del proyecto. Por eso se pueden
                   pasar a responder_filtro() sin tocarle el filtro a nadie
                   mas.

                   Antes eran el bloque generico viejo: armaban las celdas a
                   mano y NO mandaban la primera columna, la del checkbox de
                   seleccion. El <thead> declara 1 + N columnas y el filtro
                   devolvia N: DataTables mapea aaData POR POSICION, asi que
                   la ultima columna se quedaba sin dato y cortaba con
                   "Requested unknown parameter". El listado se veia bien y se
                   rompia apenas se filtraba. Es exactamente lo que pasaba en
                   Marcas y en Compras.

                   Ademas llamaban a filtrar() SIN el codigo de usuario, con
                   lo cual el filtro se guardaba en una bolsa comun y el que
                   ponia uno se lo aplicaba a todos los que estuvieran usando
                   el sistema. Con usuario_de_sesion() Proveedores pasa a
                   tener, como Compras y Marcas:

                     - filtros propios de cada usuario
                     - "Fijar este filtro"
                     - el escapado que cerro la inyeccion SQL
                     - errores del procedimiento devueltos como JSON, en vez
                       de un fatal de PHP en crudo

                   El usuario NUNCA sale del POST: si viniera del formulario,
                   cualquiera podria mandar el codigo de otro y escribirle el
                   filtro.
                   ------------------------------------------------------------- */
                case "filtrar6":
        header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO de
           los siete campos para entrar, y si faltaba cualquier otro el acceso
           a $_POST tiraba warning y el procedimiento recibia basura. Van con
           isset() sobre los que de verdad hacen falta, y los opcionales se
           resuelven con un valor por defecto. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'asc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


    case "borrar6":
        header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


                case "filtrar7":
     header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO
           de los siete campos para entrar. Si faltaba cualquier otro, el
           acceso a $_POST tiraba warning y el procedimiento recibia basura.
           Van con isset() sobre los que de verdad hacen falta, y los
           opcionales se resuelven con un valor por defecto. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'desc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


    case "borrar7":
       header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;       
        
        
         
                case "filtrar8":
        header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO
           de los siete campos para entrar. Si faltaba cualquier otro, el
           acceso a $_POST tiraba warning y el procedimiento recibia basura.
           Van con isset() sobre los que de verdad hacen falta, y los
           opcionales se resuelven con un valor por defecto. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'desc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


    case "borrar8":
       header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;  


              case "filtrar9":
            header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO
           de los siete campos para entrar. Si faltaba cualquier otro, el
           acceso a $_POST tiraba warning y el procedimiento recibia basura.
           Van con isset() sobre los que de verdad hacen falta, y los
           opcionales se resuelven con un valor por defecto. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'desc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


    case "borrar9":
     header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break; 
        
             case "filtrar10":
        header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO
           de los siete campos para entrar. Si faltaba cualquier otro, el
           acceso a $_POST tiraba warning y el procedimiento recibia basura.
           Van con isset() sobre los que de verdad hacen falta, y los
           opcionales se resuelven con un valor por defecto. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'desc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;

    case "borrar10":
        header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;        
        
                /* -------------------------------------------------------------
                   IMPUESTOS

                   filtrar11 / borrar11 los usa SOLO IMPUESTOS: lo comprobe contra
                   los once filtro_*.js del proyecto. Por eso se pueden pasar a
                   responder_filtro() sin tocarle el filtro a nadie mas.

                   Antes eran el bloque generico viejo: armaban las celdas a
                   mano y NO mandaban la primera columna, la del checkbox de
                   seleccion. El <thead> declara 1 + N columnas y el filtro
                   devolvia N: DataTables mapea aaData POR POSICION, asi que la
                   ultima columna se quedaba sin dato y cortaba con "Requested
                   unknown parameter". El listado se veia bien y se rompia
                   apenas se filtraba.

                   Ademas llamaban a filtrar() SIN el codigo de usuario, con lo
                   cual el filtro se guardaba en una bolsa comun y el que ponia
                   uno se lo aplicaba a todos los que estuvieran usando el
                   sistema. Con usuario_de_sesion() este modulo pasa a tener,
                   como Compras y Marcas:

                     - filtros propios de cada usuario
                     - "Fijar este filtro"
                     - el escapado que cerro la inyeccion SQL
                     - errores del procedimiento devueltos como JSON, en vez de
                       un fatal de PHP en crudo

                   El usuario NUNCA sale del POST: si viniera del formulario,
                   cualquiera podria mandar el codigo de otro y escribirle el
                   filtro.
                   ------------------------------------------------------------- */
                case "filtrar11":
        header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO de
           los siete campos para entrar, y si faltaba cualquier otro el acceso
           a $_POST tiraba warning y el procedimiento recibia basura. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'desc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


    case "borrar11":
        header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


                /* -------------------------------------------------------------
                   MONEDAS

                   filtrar12 / borrar12 los usa SOLO MONEDAS: lo comprobe contra
                   los once filtro_*.js del proyecto. Por eso se pueden pasar a
                   responder_filtro() sin tocarle el filtro a nadie mas.

                   Antes eran el bloque generico viejo: armaban las celdas a
                   mano y NO mandaban la primera columna, la del checkbox de
                   seleccion. El <thead> declara 1 + N columnas y el filtro
                   devolvia N: DataTables mapea aaData POR POSICION, asi que la
                   ultima columna se quedaba sin dato y cortaba con "Requested
                   unknown parameter". El listado se veia bien y se rompia
                   apenas se filtraba.

                   Ademas llamaban a filtrar() SIN el codigo de usuario, con lo
                   cual el filtro se guardaba en una bolsa comun y el que ponia
                   uno se lo aplicaba a todos los que estuvieran usando el
                   sistema. Con usuario_de_sesion() este modulo pasa a tener,
                   como Compras y Marcas:

                     - filtros propios de cada usuario
                     - "Fijar este filtro"
                     - el escapado que cerro la inyeccion SQL
                     - errores del procedimiento devueltos como JSON, en vez de
                       un fatal de PHP en crudo

                   El usuario NUNCA sale del POST: si viniera del formulario,
                   cualquiera podria mandar el codigo de otro y escribirle el
                   filtro.
                   ------------------------------------------------------------- */
                case "filtrar12":
        header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO de
           los siete campos para entrar, y si faltaba cualquier otro el acceso
           a $_POST tiraba warning y el procedimiento recibia basura. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'desc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


    case "borrar12":
        header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;


                   case "filtrar13":
        header('Content-Type: application/json; charset=utf-8');

        /* Antes las condiciones iban con OR: alcanzaba con que llegara UNO
           de los siete campos para entrar. Si faltaba cualquier otro, el
           acceso a $_POST tiraba warning y el procedimiento recibia basura.
           Van con isset() sobre los que de verdad hacen falta, y los
           opcionales se resuelven con un valor por defecto. */
        if (!isset($_POST["tabla"], $_POST["nombrecampos"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna a filtrar."));
            break;
        }

        try {
            $datos = $funciones->filtrar(
                $_POST["tabla"],
                $_POST["nombrecampos"],
                isset($_POST["filtro"]) ? $_POST["filtro"] : '=',
                isset($_POST["valor"])  ? $_POST["valor"]  : '',
                isset($_POST["valor2"]) ? $_POST["valor2"] : '',
                isset($_POST["orden"])  ? $_POST["orden"]  : 'desc',
                isset($_POST["tipo"])   ? $_POST["tipo"]   : '',
                usuario_de_sesion(),
                (isset($_POST["fijado"]) && $_POST["fijado"] == '1') ? 1 : 0
            );
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break;

    case "borrar13":
        header('Content-Type: application/json; charset=utf-8');

        if (!isset($_POST["tabla1"], $_POST["nombrecampos1"])) {
            http_response_code(400);
            echo json_encode(array("error" => "Falta la tabla o la columna."));
            break;
        }

        try {
            $datos = $funciones->borrar($_POST["tabla1"], $_POST["nombrecampos1"], usuario_de_sesion());
            responder_filtro($datos);
        } catch (Exception $e) {
            error_filtro($e);
        }
        break; 


}
?>