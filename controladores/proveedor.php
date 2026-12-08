<?php
    /* TODO: Llamando Clases */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Proveedor.php");
    
/* -------------------------------------------------------------------------
   SESION

   Antes la primera linea util era

       $codigo_usuario_sesion = $_SESSION["codusu"];

   sin comprobar nada. Si la sesion expiraba con el modal abierto eso tiraba
   un warning de PHP que, con display_errors, salia impreso ANTES del JSON:
   la respuesta llegaba corrupta y el usuario veia "error" sin ninguna pista
   de que se le habia caido la sesion.
   ------------------------------------------------------------------------- */
if (!isset($_SESSION["codusu"])) {
    header('Content-Type: application/json; charset=utf-8');
    http_response_code(401);
    echo json_encode(array("success" => false, "error" => "Sesion expirada. Volve a iniciar sesion."));
    exit;
}
$codigo_usuario_sesion = (int)$_SESSION["codusu"];

$op = isset($_GET["op"]) ? $_GET["op"] : '';

/* -------------------------------------------------------------------------
   LAS OPERACIONES QUE ESCRIBEN, SOLO POR POST Y CON TOKEN

   Sin esto, "eliminar" se podia disparar desde cualquier lado: bastaba con
   que alguien lograra que tu navegador pidiera una URL. El token lo genera
   el formulario y viaja en el POST; una pagina de otro sitio no puede leerlo.

   hash_equals y no ==: compara en tiempo constante.
   ------------------------------------------------------------------------- */
if (in_array($op, array("guardar", "eliminar"), true)) {
    header('Content-Type: application/json; charset=utf-8');

    if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
        http_response_code(405);
        echo json_encode(array("success" => false, "error" => "Metodo no permitido."));
        exit;
    }
    if (!isset($_SESSION["csrf"]) || !isset($_POST["csrf"])
        || !hash_equals($_SESSION["csrf"], $_POST["csrf"])) {
        http_response_code(403);
        echo json_encode(array("success" => false, "error" => "La pagina expiro. Recargala y volve a intentar."));
        exit;
    }
}

/* -------------------------------------------------------------------------
   RESPUESTA JSON A PRUEBA DE ACENTOS

   json_encode() devuelve FALSE ante un byte que no sea UTF-8 valido, y los
   textos llegan de SQL Server en Windows-1252. Un nombre con tilde dejaba el
   cuerpo VACIO y el navegador -que espera JSON- se iba por el camino de error
   sin poder decir por que.
   ------------------------------------------------------------------------- */
if (!function_exists('respuesta_json')) {
    function respuesta_json($datos) {
        array_walk_recursive($datos, function (&$v) {
            if (is_string($v) && function_exists('mb_check_encoding')
                && !mb_check_encoding($v, 'UTF-8')) {
                $v = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
        });
        return json_encode($datos);
    }
}

    /* TODO: Inicializando clase */
    $prov = new Proveedor();
    switch($_GET["op"]){               
        /* TODO: Listado de registros formato JSON para Datatable JS */
         case "listar":
            $datos=$prov->get_prov();
            $data=Array();
             foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* Aca se agregaban dos celdas con los botones Editar y Eliminar y
       una tercera vacia. Se sacaron: la grilla ya no tiene esas columnas.
       Si sobran celdas, DataTables corta con "Requested unknown parameter". */
    /* Primera celda: el checkbox de seleccion, igual que la grilla del detalle
       de una compra. La arma el SERVIDOR y no el navegador porque DataTables
       mapea aaData POR POSICION: una columna que el servidor no manda revienta
       con "Requested unknown parameter".

       array_unshift y no un $sub_array[] al final: la columna va primera.

       data-id lleva el codigo de la fila, para poder hacer algo con lo marcado
       sin tener que volver a leer la tabla. */
    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
    array_unshift($sub_array,
        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}


            
            

            /* =============================================================
               EL NUMERO DE PETICION

               Esto decia "sEcho"=>1, fijo. DataTables numera cada peticion y
               al recibir la respuesta hace

                   if (draw * 1 < settings.iDraw) return;

               es decir DESCARTA EN SILENCIO cualquier respuesta cuyo numero
               sea menor que el que espera, y ni siquiera saca el
               "Procesando...". Con el 1 fijo, la primera carga funciona y
               todo ajax.reload() posterior queda a merced de cual de los dos
               nombres use DataTables. Hay que devolver el que mando el
               cliente, con los dos nombres.
               ============================================================= */
            $draw = 1;
            if (isset($_POST["draw"]))      { $draw = intval($_POST["draw"]); }
            elseif (isset($_GET["draw"]))   { $draw = intval($_GET["draw"]); }
            elseif (isset($_POST["sEcho"])) { $draw = intval($_POST["sEcho"]); }
            elseif (isset($_GET["sEcho"]))  { $draw = intval($_GET["sEcho"]); }

            $total = count($data);

            echo respuesta_json(array(
                "draw"                 => $draw,
                "recordsTotal"         => $total,
                "recordsFiltered"      => $total,
                "sEcho"                => $draw,
                "iTotalRecords"        => $total,
                "iTotalDisplayRecords" => $total,
                "aaData"               => $data));
            break;

            
      /* ---------------------------------------------------------------------
         MOSTRAR UN PROVEEDOR

         Que cambio:

         1. VUELVE JSON DE VERDAD, con su encabezado. Antes se lo sacaba a
            proposito, porque el editar() de este modulo hacia
            JSON.parse(data) a mano y con el encabezado jQuery ya venia
            parseado -y JSON.parse de un objeto lanza-. Ese editar() se
            reescribio: ahora usa $.ajax con dataType:'json', igual que
            Marcas, asi que el encabezado es lo correcto.

         2. TIENE try/catch. Si buscar_prov falla, antes no se imprimia NADA:
            respuesta vacia, y el modal se abria con todo en blanco sin decir
            por que.

         3. SI NO HAY FILA, LO DICE. El "if (count > 0)" sin else dejaba el
            cuerpo vacio para un codigo que no existe. Con buscar_prov tal
            como esta hoy eso pasa de verdad: sus dos INNER JOIN a estados y
            a ciudad hacen desaparecer la fila entera si el proveedor no tiene
            ciudad o no tiene estado cargado. Ver prov_buscar.sql.

         4. El array_merge se queda. Lo que devuelva buscar_prov pasa TAL CUAL
            a la respuesta, asi que el dia que el procedimiento devuelva los
            sellos de auditoria la pestaña se llena sola, sin tocar este
            archivo. Las claves nombradas a mano siguen ganando porque van
            despues.
         --------------------------------------------------------------------- */
      case "mostrar":
        header('Content-Type: application/json; charset=utf-8');

        $codigo = isset($_POST["codprov"]) ? trim($_POST["codprov"]) : '';
        if ($codigo === '' || !is_numeric($codigo)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo invalido."));
            break;
        }

        try {
            $datos = $prov->get_prov_x_id((int)$codigo);

            if (!is_array($datos) || count($datos) === 0) {
                http_response_code(404);
                echo respuesta_json(array("success" => false,
                    "error" => "No se encontro el proveedor " . $codigo . "."));
                break;
            }

            $output = array();
            foreach ($datos as $row) {
                $output["codprov"]      = isset($row["codprov"])      ? $row["codprov"]      : '';
                $output["nomprov"]      = isset($row["nomprov"])      ? $row["nomprov"]      : '';
                $output["contacto"]     = isset($row["contacto"])     ? $row["contacto"]     : '';
                $output["telefono"]     = isset($row["telefono"])     ? $row["telefono"]     : '';
                $output["email"]        = isset($row["email"])        ? $row["email"]        : '';
                $output["direccion"]    = isset($row["direccion"])    ? $row["direccion"]    : '';
                $output["codciu"]       = isset($row["codciu"])       ? $row["codciu"]       : '';
                $output["nomciu"]       = isset($row["nomciu"])       ? $row["nomciu"]       : '';
                $output["CodigoPostal"] = isset($row["CodigoPostal"]) ? $row["CodigoPostal"] : '';
                $output["pais"]         = isset($row["pais"])         ? $row["pais"]         : '';
                $output["ruc"]          = isset($row["ruc"])          ? $row["ruc"]          : '';

                /* Las dos grafias. La columna es sitioWeb; este controlador
                   venia devolviendo SitioWeb, y el campo del formulario tenia
                   el id en minuscula mientras el JS lo buscaba en mayuscula.
                   Se manda con las dos claves y el JS toma la que venga. */
                $output["sitioWeb"]     = isset($row["sitioWeb"])     ? $row["sitioWeb"]     : '';
                $output["SitioWeb"]     = $output["sitioWeb"];

                $output["codesta"]      = isset($row["codesta"])      ? $row["codesta"]      : '';
                $output["nomesta"]      = isset($row["nomesta"])      ? $row["nomesta"]      : '';

                /* Auditoria. Los procedimientos no escriben todos igual el
                   alias -unos creado_por, otros creada_por-, asi que se
                   aceptan los dos y se devuelve uno solo. Mientras
                   buscar_prov no los traiga, quedan vacios y la pestaña
                   muestra rayas: el formulario ya esta, faltan los datos. */
                $output["fecha_alta"]         = isset($row["fecha_alta"])         ? $row["fecha_alta"]         : '';
                $output["fecha_modificacion"] = isset($row["fecha_modificacion"]) ? $row["fecha_modificacion"] : '';
                $output["fecha_baja"]         = isset($row["fecha_baja"])         ? $row["fecha_baja"]         : '';
                $output["creado_por"]         = isset($row["creado_por"])     ? $row["creado_por"]
                                              : (isset($row["creada_por"])    ? $row["creada_por"]    : '');
                $output["modificado_por"]     = isset($row["modificado_por"]) ? $row["modificado_por"]
                                              : (isset($row["modificada_por"]) ? $row["modificada_por"] : '');
            }

            $output = array_merge($row, $output);
            $output["success"] = true;

            echo respuesta_json($output);

        } catch (Exception $e) {
            error_log('[proveedor] mostrar ' . $codigo . ': ' . $e->getMessage());
            http_response_code(500);
            echo respuesta_json(array("success" => false,
                "error" => "No se pudo abrir el proveedor."));
        }
        break;


             /* ---------------------------------------------------------------
                GUARDAR

                DOS ARREGLOS, Y EL PRIMERO ES EL QUE HACIA QUE "NO GUARDARA".

                1. EL CODIGO VACIO AHORA VIAJA COMO NULL, NO COMO "".

                   En un alta el formulario manda codprov vacio. Eso
                   llegaba al procedimiento como cadena vacia, que SQL Server
                   convierte sola a 0 al meterla en un parametro INT. Y el
                   procedimiento decide que hacer justamente por ahi:

                       IF (@Codigo IS NOT NULL AND @PuedeActualizar = 1) ...
                       IF (@Codigo IS NULL     AND @PuedeGuardar    = 1) ...

                   Con 0, la primera condicion da verdadero y NUNCA se llega a
                   la segunda, que es la rama del alta. Si ademas el usuario no
                   tiene permiso de Actualizar, las dos condiciones dan falso:
                   el procedimiento TERMINA SIN HACER NADA Y SIN DAR ERROR.

                   Eso es exactamente lo que se veia: apretabas Guardar, no
                   pasaba nada, y en el log del servidor no habia ni una linea,
                   porque no hubo ninguna excepcion que registrar. Lo comprobe:
                   ni un solo "[proveedor] guardar:" en el error.log de Apache.

                   Mandando NULL, un alta entra por la rama del alta, que es la
                   que el procedimiento tiene escrita para eso.

                2. LOS CAMPOS SE LEEN CON isset().

                   Antes iban como $_POST["algo"] directo. Si por lo que fuera
                   un campo no llegaba, PHP emitia un Warning, y con
                   display_errors encendido ESE WARNING SE IMPRIME EN EL CUERPO
                   DE LA RESPUESTA, antes del JSON. El navegador pide
                   dataType:"json", no puede parsear eso, y se va por el camino
                   de error aunque el registro se haya guardado.
                --------------------------------------------------------------- */
             case "guardar":
        $codprov = isset($_POST["codprov"]) ? $_POST["codprov"] : '';
        $nomprov = isset($_POST["nomprov"]) ? $_POST["nomprov"] : '';
        $contacto = isset($_POST["contacto"]) ? $_POST["contacto"] : '';
        $telefono = isset($_POST["telefono"]) ? $_POST["telefono"] : '';
        $email = isset($_POST["email"]) ? $_POST["email"] : '';
        $direccion = isset($_POST["direccion"]) ? $_POST["direccion"] : '';
        $codciu = isset($_POST["codciu"]) ? $_POST["codciu"] : '';
        $CodigoPostal = isset($_POST["CodigoPostal"]) ? $_POST["CodigoPostal"] : '';
        $pais = isset($_POST["pais"]) ? $_POST["pais"] : '';
        $ruc = isset($_POST["ruc"]) ? $_POST["ruc"] : '';
        $sitioWeb = isset($_POST["sitioWeb"]) ? $_POST["sitioWeb"] : '';
        $codesta = isset($_POST["codesta"]) ? $_POST["codesta"] : '';

                /* Cadena vacia -> NULL. Ver el punto 1 de arriba. */
                $codprov = (trim((string)$codprov) === '') ? null : $codprov;

                 try {
                $prov->insert_prov(
                    $codigo_usuario_sesion /* antes $_POST["codususe"]: editable desde el navegador */,
                    $codprov,
                    $nomprov,
                    $contacto,
                    $telefono,
                    $email,
                    $direccion,
                    $codciu,
                    $CodigoPostal,
                    $pais,
                    $ruc,
                    $sitioWeb,
                    $codesta
                );
                     echo respuesta_json(array("success" => true));

                 } catch (Exception $e) {
                     error_log('[proveedor] guardar: ' . $e->getMessage());
                     http_response_code(500);

                     /* Los RAISERROR del procedimiento estan escritos para
                        leerse -"No tienes permiso para guardar o actualizar"-
                        asi que se dejan pasar; cualquier otra cosa se cambia
                        por un texto generico, porque un error de motor le
                        cuenta al que lo lea como esta hecha la base. */
                     $msg = $e->getMessage();
                     $para_el_usuario = 'No se pudo guardar. No se registro ningun cambio.';

                     /* =====================================================
                        YA EXISTE OTRO REGISTRO CON ESE VALOR

                        Este es el caso que quedaba escondido detras del
                        mensaje generico. La tabla tiene indices UNIQUE, y
                        cuando se repite un valor SQL Server contesta algo asi:

                            Infraccion de la restriccion UNIQUE KEY
                            'UQ__Proveedo__AB6E6164A78A1981'. No se puede
                            insertar una clave duplicada en el objeto
                            'dbo.Proveedores'. El valor de la clave duplicada
                            es (tonyozunac@gmail.com).

                        El texto dice EXACTAMENTE cual es el valor repetido,
                        que es justo lo unico que le sirve a quien esta
                        cargando el formulario. Antes se descartaba entero y
                        salia "No se pudo guardar", sin decir que el email ya
                        estaba usado por otro. Se veia como si el boton no
                        anduviera.

                        El SQLSTATE 23000 es "violacion de una restriccion de
                        integridad" y es el mismo numero venga el texto en
                        castellano o en ingles.
                        ===================================================== */
                     if (strpos($msg, '23000') !== false
                         && (stripos($msg, 'UNIQUE') !== false
                             || stripos($msg, 'duplicada') !== false
                             || stripos($msg, 'duplicate') !== false)) {

                         $valor = '';
                         if (preg_match('/\(([^()]*)\)\s*\.?\s*$/u', trim($msg), $mm)) {
                             $valor = ' (' . trim($mm[1]) . ')';
                         }
                         echo respuesta_json(array("success" => false,
                             "error" => 'Ya existe otro registro con ese valor' . $valor
                                      . '. Ese dato no se puede repetir.'));
                         break;
                     }

                     if (stripos($msg, 'No tienes permiso') !== false) {
                         $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                         if (trim($limpio) !== '') { $para_el_usuario = trim($limpio); }
                     }
                     echo respuesta_json(array("success" => false, "error" => $para_el_usuario));
                 }
                 break;



   /* ---------------------------------------------------------------------
      ELIMINAR

      Como estaba:

          case "eliminar";                                   <- punto y coma
              $prov->eliminar_prov($_POST["UsuarioID"], $_POST["codprov"]);
              break;

      Dos problemas serios en dos lineas:

      1. El UsuarioID venia del POST. Un campo del formulario se edita desde
         el navegador, asi que cualquiera podia borrar a nombre de otra
         persona -y el procedimiento comprueba los permisos DE ESE usuario,
         no de quien realmente aprieta el boton-. Ahora sale de la sesion.
      2. No respondia nada: ni JSON, ni codigo de error. El JS no tenia forma
         de saber si el borrado habia salido bien, y cantaba "Registro
         Eliminado" siempre.

      El "case ... ;" en vez de "case ... :" PHP lo acepta -son equivalentes-
      pero es lo que delata que esto nunca se reviso.

      Que hace el borrado -baja logica o borrado real- no lo decide este
      archivo: lo decide la fila 'borrado_modo' de dbo.configuracion, que lee
      el procedimiento EliminarProveedor.
      --------------------------------------------------------------------- */
   case "eliminar":
        $codigo = isset($_POST["codprov"]) ? trim($_POST["codprov"]) : '';

        if ($codigo === '' || !is_numeric($codigo)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo invalido."));
            break;
        }

        try {
            $prov->eliminar_prov($codigo_usuario_sesion, (int)$codigo);
            echo respuesta_json(array("success" => true));

        } catch (Exception $e) {
            /* Los RAISERROR del procedimiento son mensajes pensados para
               leerse -"No tienes permiso para eliminar", "El registro 9 no
               existe", "hay registros que usan este..."- asi que se dejan
               pasar. Cualquier otra cosa se cambia por un texto generico: un
               error de motor le cuenta al que lo lea como esta hecha la base. */
            $msg = $e->getMessage();
            error_log('[proveedor] eliminar ' . $codigo . ': ' . $msg);

            $para_el_usuario = 'No se pudo eliminar. No se registro ningun cambio.';

            /* =============================================================
               EL REGISTRO ESTA EN USO

               Este caso NO lo cubria el filtro de frases de abajo, y es el
               que mas pasa. El procedimiento de borrado hace un DELETE
               directo, sin comprobar si alguien usa el registro; cuando lo
               usa, quien lo rechaza es la clave foranea de SQL Server, con un
               texto como:

                   Instruccion DELETE en conflicto con la restriccion
                   REFERENCE 'FK__Compras__codprov__2BD46C74'. El conflicto ha
                   aparecido en la base de datos 'Veterinaria', tabla
                   'dbo.Compras', column 'codprov'.

               Ninguna de las frases de la lista aparece ahi, asi que el
               usuario recibia el mensaje generico "No se pudo eliminar" sin
               ninguna pista de por que. En el log de Apache estaban todos los
               intentos, con el nombre de la tabla incluido.

               El SQLSTATE 23000 es "violacion de una restriccion de
               integridad", y es el mismo numero venga el texto en castellano o
               en ingles. De la tabla que aparece en el mensaje sale el nombre
               que se le muestra a la persona.
               ============================================================= */
            if (strpos($msg, '23000') !== false
                || stripos($msg, 'REFERENCE') !== false
                || stripos($msg, 'FOREIGN KEY') !== false) {

                $donde = '';
                if (preg_match("/tabl[ae]\s+'(?:dbo\.)?([A-Za-z0-9_]+)'/i", $msg, $mm)) {
                    $donde = ' en ' . $mm[1];
                }
                echo respuesta_json(array("success" => false,
                    "error" => 'No se puede eliminar: hay registros' . $donde
                             . ' que lo estan usando. Cambiale el estado en vez de borrarlo.'));
                break;
            }

            foreach (array('No tienes permiso', 'no existe', 'ya estaba dado de baja', 'No se puede eliminar') as $pedazo) {
                if (stripos($msg, $pedazo) !== false) {
                    $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                    if (trim($limpio) !== '') { $para_el_usuario = trim($limpio); }
                    break;
                }
            }
            http_response_code(500);
            echo respuesta_json(array("success" => false, "error" => $para_el_usuario));
        }
        break;



}
?>


