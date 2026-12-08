<?php

/* =========================================================================
   LOS TITULOS DE LA GRILLA, EN UN SOLO LUGAR

   Este archivo tiene dos modos:

   1. cabeceras_th('COMPRAS') -> imprime UNICAMENTE los <th> de los campos.
      Es el que usan los index.php: el doctype, la <table>, el <th> de la
      columna de seleccion y el </thead> los sigue poniendo cada modulo, que
      es donde estaban siempre.

   2. El modo viejo, por ?param=..., que devuelve un documento HTML entero.
      Se deja intacto para no romper a quien todavia lo llame asi.

   CRITERIO DE LAS COLUMNAS -- ojo con esto:
   - `estado='SI'`  -> la columna SE VE EN LA LISTA. Es lo unico que decide
     que titulos salen aca.
   - `visible`      -> NO tiene nada que ver con la grilla: decide si el
     campo aparece en "Insertar Campos". Filtrar por visible aca era el bug:
     numero_oc tiene visible='NO' -para que no se pueda sacar desde Insertar
     Campos- y el thead se quedaba sin el titulo NUMERO OC mientras la
     columna de datos si llegaba. Los titulos salian corridos una posicion.
   - `orden`        -> la posicion. En NULL manda codcamp, o sea el orden de
     siempre.

   Este criterio TIENE que ser el mismo que usa el procedimiento `listar`
   para armar las celdas. Si no, los titulos salen en un orden y los datos
   en otro.
   ========================================================================= */

/* Los textos vienen de SQL Server en Windows-1252 (la conexion no fija
   CharacterSet=UTF-8) y la pagina se sirve como UTF-8. Sin convertir, PHP ve
   la 'U' acentuada de NUMERO OC como byte invalido y htmlspecialchars() la
   reemplaza por el caracter de reemplazo: el titulo llega al DOM como
   "N?MERO OC".

   No es solo un problema visual: el filtro le manda al procedimiento el
   texto de la cabecera TAL COMO ESTA EN EL DOM, y con el caracter roto
   dbo.campos.nomcampver nunca coincide, asi que el filtro devuelve cero
   filas sin dar ningun error.

   mb_check_encoding primero: si el texto ya es UTF-8 valido se devuelve
   intacto, asi esto es inofensivo si algun dia la conexion pasa a UTF-8. */
if (!function_exists('cabeceras_utf8')) {
    function cabeceras_utf8($v) {
        if (!is_string($v)) { return $v; }
        if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
            return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
        }
        return $v;
    }
}

/* Imprime los <th> de los campos de una tabla. Nada mas que eso.

   El nombre de la tabla va como parametro de la consulta y no concatenado:
   es lo unico variable y asi no hay forma de inyectar. */
if (!function_exists('cabeceras_th')) {
    function cabeceras_th($tabla) {
        $conn = conexion_sqlsrv();   /* usuario y contrasena en conexion/credenciales.php */

        $sql = "SELECT c.nomcampver
                FROM dbo.campos c
                INNER JOIN dbo.tabla t ON c.codtab = t.codtab
                WHERE t.nomtab = ? AND c.estado = 'SI'
                ORDER BY ISNULL(c.orden, c.codcamp), c.codcamp";

        $stmt = sqlsrv_query($conn, $sql, array($tabla));

        if ($stmt === false) {
            /* Sin print_r(sqlsrv_errors()) en pantalla: ese volcado muestra
               servidor, usuario y estado del driver a cualquiera que abra la
               pagina. El detalle va al log. */
            error_log('[cabeceras_th] ' . print_r(sqlsrv_errors(), true));
            sqlsrv_close($conn);
            die('No se pudieron leer las columnas de la grilla.');
        }

        while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
            echo '<th>' . htmlspecialchars(cabeceras_utf8($row['nomcampver']), ENT_QUOTES, 'UTF-8') . ' </th>';
        }

        sqlsrv_free_stmt($stmt);
        sqlsrv_close($conn);
    }
}


/* ------------------------------------------------------------------------
   MODO VIEJO: ?param=<tabla> devuelve la pagina entera.
   Se conserva tal cual estaba, solo que los <th> los arma cabeceras_th().
   ------------------------------------------------------------------------ */
if (isset($_GET['param'])) {
    $param = $_GET['param'];

    echo "<!DOCTYPE html>";
    echo "<html>";
    echo "<head>";
    echo "<style>
            table { width: 100%; }
            th, td { padding: 8px; text-align: left; position: relative; }
            .dropdown-content { display: none; position: absolute; background-color: #f9f9f9; min-width: 200px; box-shadow: 0px 8px 16px 0px rgba(0,0,0,0.2); padding: 10px; z-index: 1000; }
            th.active .dropdown-content { display: block; }
            th .dropdown-content input[type='text'], th .dropdown-content button { width: 100%; padding: 5px; margin-top: 5px; }
            button {
                border: none; /* Quita los bordes */
                padding: 10px 40px; /* Ajusta el tamaño de los botones */
            }
            #tabla_datos th {
    white-space: nowrap;   /* Evita que el texto se corte en varias líneas */
    width: auto;           /* Ajusta el ancho al contenido */
}


        </style>";
    echo "</head>";
    echo "<body>";
    echo "<table id='tabla_datos' name='" . htmlspecialchars($param) . "' class='display nowrap' style='width:100%'>";
    echo "<thead><tr>";

    cabeceras_th($param);

    // Agregar columnas adicionales
    echo '<th>Editar</th>  <th>Eliminar</th>'
    . '<th><div class="dropdown">
    <button class="btn btn-light btn-sm dropdown-toggle" type="button" data-bs-toggle="dropdown" aria-expanded="false">

    </button>
    <ul class="dropdown-menu dropdown-menu-light"> <!-- Bootstrap: hace el fondo más claro -->

        <li><a class="dropdown-item" id="btn-insert" href="#" >Insertar Campos</a></li>
    </ul>
</div>
</th>';
    echo "</tr>";
    echo '</thead>';
    echo '</table>';
    echo "</body>";
    echo "</html>";
}

?>
