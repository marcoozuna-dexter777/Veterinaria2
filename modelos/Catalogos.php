<?php
/* =====================================================================
   Catalogos: las listas que alimentan los <select> de los formularios.

   Why: cada vista abria su propia conexion con sqlsrv_connect() y la
   password escrita al lado, una vez por combo. En formulario_compras.php
   eran 6 conexiones y 6 copias de la credencial; en todo el proyecto la
   consulta "SELECT codesta, nomesta FROM estados" estaba repetida 15
   veces. Con esto la consulta vive en un solo lugar y la credencial se
   queda donde siempre debio estar: en conexion/conexion.php.

   Todos los metodos devuelven las columnas renombradas a id / texto. Eso
   es lo que permite que una sola funcion opciones() pinte cualquier
   combo sin saber como se llaman las columnas de cada tabla.

   Por ahora estan solo los catalogos que usa Compras. Cuando se migre
   otro modulo se agrega su entrada al mapa de abajo: es una linea.
   ===================================================================== */
class Catalogos extends Conectar {

    /* ------------------------------------------------------------------
       EL MAPA DE CATALOGOS

       Antes cada metodo tenia su SELECT escrito a mano. Ahora los nombres
       de tabla y columnas viven aca, una sola vez, y de este mapa salen
       las tres cosas que hacen falta: la lista para el combo, la busqueda
       por nombre, y la firma que dice si el catalogo cambio.

       Que sea un mapa fijo del codigo tambien es lo que hace seguro
       recibir el nombre del catalogo desde el navegador: lo que llega se
       usa como CLAVE de este arreglo, nunca como texto dentro de una
       consulta. Un nombre que no este aca simplemente no existe.
       ------------------------------------------------------------------ */
    private static $defs = array(
        'estados'       => array('tabla' => 'estados',         'id' => 'codesta',                'texto' => 'nomesta'),
        'proveedores'   => array('tabla' => 'Proveedores',     'id' => 'codprov',                'texto' => 'nomprov'),
        'almacenes'     => array('tabla' => 'almacenes',       'id' => 'codigo_almacen',         'texto' => 'nombre_almacen'),
        'monedas'       => array('tabla' => 'tipo_de_monedas', 'id' => 'codigo_tipo_de_monedas', 'texto' => 'nombre_tipo_de_monedas'),
        'centros_costo' => array('tabla' => 'centro_costo',    'id' => 'codigo_centro_costo',    'texto' => 'nombre_centro_costo'),
        /* Ciudades: lo pide el combo Ciudad del formulario de Proveedores.

           Ese combo estaba llenandose con estados(): copiaron el bloque del
           combo Estado de al lado y no le cambiaron la llamada. La etiqueta
           decia "Ciudad", la lista mostraba Pendiente / Procesando / Enviado,
           y como el <select> es required, al guardar se escribia un CODIGO DE
           ESTADO en Proveedores.codciu. Por eso los proveedores cargados
           ultimamente apuntan a la ciudad 1 o 2.

           OJO con el nombre de la tabla: 'ciudad', en singular. */
        'ciudades'      => array('tabla' => 'ciudad',          'id' => 'codciu',                 'texto' => 'nomciu'),
        /* Compras ya no usa este catalogo: deposito y almacen eran la misma
           cosa duplicada y quedo solo almacen. Se deja la entrada porque no
           molesta y por si otro modulo lo necesita, pero hoy no lo pinta
           nadie. OJO: no confundir esta tabla 'deposito' con
           'departamentos', que usa los MISMOS nombres de columna
           -coddep, nomdep- y es la division geografica que usa Distritos. */
        'depositos'     => array('tabla' => 'deposito',        'id' => 'coddep',                 'texto' => 'nomdep'),
        'distritos'     => array('tabla' => 'distritos',       'id' => 'coddis',                 'texto' => 'nomdis'),
        /* Unidades de medida: lo pide el combo de cada linea del detalle de
           Solicitud de Compra. OJO con los nombres de columna: la tabla se
           llama unidad_medida pero la clave es codigo_unidad, sin el
           '_medida'. */
        'unidades'      => array('tabla' => 'unidad_medida',   'id' => 'codigo_unidad',          'texto' => 'nombre_unidad'),
        /* Roles: lo pide el combo "Rol que aprueba" de Niveles de Aprobacion.
           Cada nivel del circuito lo responde un rol, no una persona. */
        'roles'         => array('tabla' => 'Roles',           'id' => 'codrol',                 'texto' => 'nomrol'),
        /* Especies: lo pide el combo del formulario de Mascotas. Las RAZAS
           no estan aca a proposito: dependen de la especie elegida, asi que
           no son una lista fija y se piden por
           controladores/mascotas.php?op=razas cuando se elige la especie. */
        'especies'      => array('tabla' => 'Especies',        'id' => 'codigo_especie',         'texto' => 'nombre_especie'),
        /* Tipos de producto y marcas: los piden los dos filtros de Abrir
           Inventario. AbrirInventario ya los aceptaba (@codtip,
           @codigo_marca) pero la pantalla no tenia combo porque faltaban
           aca. OJO con los nombres: la tabla es 'tipodeproducto', todo
           junto y en minuscula, y su clave es 'codtip', no
           'codigo_tipo_producto'. */
        'tipos_producto'=> array('tabla' => 'tipodeproducto',  'id' => 'codtip',                 'texto' => 'nomtip'),
        'marcas'        => array('tabla' => 'marca',           'id' => 'codigo_marca',           'texto' => 'nombre_marca'),
        /* Tipos de impuesto: lo pide el combo del formulario de Productos,
           que hasta ahora abria su propia conexion y la cerraba con
           sqlsrv_close(), dejando sin base al resto de la pagina. */
        'impuestos'     => array('tabla' => 'tipo_impuesto',   'id' => 'codigo_impuesto',        'texto' => 'nombre_impuesto'),
    );

    public static function nombres(){
        return array_keys(self::$defs);
    }

    public static function existe($nombre){
        return isset(self::$defs[$nombre]);
    }

    private function lista($sql){
        $query = parent::Conexion()->prepare($sql);
        $query->execute();
        $filas = $query->fetchAll(PDO::FETCH_ASSOC);

        /* Why: la conexion no fija CharacterSet=UTF-8, asi que los textos
           llegan en Windows-1252. Sin convertir, "Deposito Central" con
           acento sale como caracter de reemplazo en el <option>. Es el
           mismo arreglo que ya hacen get_cabeceras() en modelos/Compras.php
           y respuesta_json() en el controlador. */
        foreach ($filas as $i => $fila) {
            if (isset($fila["texto"]) && is_string($fila["texto"])
                && function_exists('mb_check_encoding')
                && !mb_check_encoding($fila["texto"], 'UTF-8')) {
                $filas[$i]["texto"] = mb_convert_encoding($fila["texto"], 'UTF-8', 'Windows-1252');
            }
        }
        return $filas;
    }

    /* Devuelve un catalogo por su nombre. Si el nombre no esta en el mapa
       devuelve lista vacia, no una consulta armada con lo que vino. */
    public function por_nombre($nombre){
        if (!self::existe($nombre)) { return array(); }
        $d = self::$defs[$nombre];
        return $this->lista("SELECT {$d['id']} AS id, {$d['texto']} AS texto
                             FROM {$d['tabla']} ORDER BY {$d['texto']}");
    }

    /* ------------------------------------------------------------------
       ESTADOS: CADA TABLA MUESTRA SOLO LOS SUYOS.

       Antes devolvia los CUARENTA de dbo.estados, que vienen de una
       plantilla de e-commerce: el combo de una marca ofrecia "Enviado",
       "En Transito" y "Certificado". Y como los nombres estaban repetidos
       -Inactivo era 7 y 17- habia dos opciones con el mismo texto que no
       se podian distinguir.

       Ahora lo resuelve dbo.estados_de, contra dbo.Estados_Tabla. SIN
       ARGUMENTO devuelve Activo / Inactivo, que es lo que necesitan trece
       de las quince pantallas que llaman aca; las que necesitan otra cosa
       -productos, solicitudes, compras, inventarios, turnos- pasan el
       nombre de su tabla:

           opciones($cat->estados());              // Activo / Inactivo
           opciones($cat->estados('productos'));   // + Descontinuado

       Una tabla que no este en la correspondencia cae en Activo /
       Inactivo, no en una lista vacia: un combo vacio no deja guardar y no
       dice por que.
       ------------------------------------------------------------------ */
    public function estados($tabla = null) {
        $query = parent::Conexion()->prepare("exec estados_de @tabla = :t");
        $query->bindValue(':t', $tabla);
        $query->execute();
        $filas = $query->fetchAll(PDO::FETCH_ASSOC);

        /* Mismo arreglo de codificacion que lista(): la conexion no fija
           CharacterSet=UTF-8 y "Verificacion" con acento saldria como
           caracter de reemplazo en el <option>. */
        foreach ($filas as $i => $fila) {
            if (isset($fila["texto"]) && is_string($fila["texto"])
                && function_exists('mb_check_encoding')
                && !mb_check_encoding($fila["texto"], 'UTF-8')) {
                $filas[$i]["texto"] = mb_convert_encoding($fila["texto"], 'UTF-8', 'Windows-1252');
            }
        }
        return $filas;
    }

    public function proveedores()   { return $this->por_nombre('proveedores'); }
    public function almacenes()     { return $this->por_nombre('almacenes'); }
    public function monedas()       { return $this->por_nombre('monedas'); }
    public function centros_costo() { return $this->por_nombre('centros_costo'); }
    public function ciudades()      { return $this->por_nombre('ciudades'); }
    public function depositos()     { return $this->por_nombre('depositos'); }
    public function distritos()     { return $this->por_nombre('distritos'); }
    public function unidades()      { return $this->por_nombre('unidades'); }
    public function roles()         { return $this->por_nombre('roles'); }
    public function especies()      { return $this->por_nombre('especies'); }
    public function tipos_producto(){ return $this->por_nombre('tipos_producto'); }
    public function marcas()        { return $this->por_nombre('marcas'); }
    public function impuestos()     { return $this->por_nombre('impuestos'); }

    /* ------------------------------------------------------------------
       USUARIOS ACTIVOS

       No va en $defs como los demas porque por_nombre() no filtra bajas:
       arma "SELECT id, texto FROM tabla ORDER BY texto" y nada mas. Para un
       combo de proveedores eso es discutible; para el SUPLENTE de un nivel
       de aprobacion es peligroso, porque elegir a alguien dado de baja deja
       el nivel con un plan de emergencia que no va a funcionar el dia que
       haga falta.

       Lo usa el combo "Suplente" de Niveles de Aprobacion.
       GuardarActualizarNivelAprobacion vuelve a comprobar la baja al
       guardar: esta lista evita el error, no lo reemplaza.
       ------------------------------------------------------------------ */
    public function usuarios_activos(){
        return $this->lista("SELECT codusu AS id, nomusu AS texto
                             FROM dbo.Usuarios
                             WHERE fecha_baja IS NULL
                             ORDER BY nomusu");
    }

    /* ------------------------------------------------------------------
       FIRMAS: una consulta que dice si algun catalogo cambio.

       El problema que resuelve: los <select> se llenan una sola vez,
       cuando PHP arma la pagina. Si alguien da de alta un proveedor
       mientras vos tenes Compras abierto, ese proveedor NO aparece por mas
       que abras y cierres el modal, porque el modal ya esta en la pagina.
       La unica salida era recargar con F5, sin ningun aviso que lo
       explicara: parecia que el alta no se habia guardado.

       La opcion obvia -pedir los 6 combos por AJAX cada vez que se abre el
       modal- son 6 consultas cada vez que alguien toca "Nuevo Registro",
       para datos que cambian una o dos veces por mes.

       Esto es el punto medio: UNA consulta que devuelve, por catalogo, la
       cantidad de filas y una suma de control de su contenido. El
       navegador la compara con la que recibio al cargar la pagina y solo
       vuelve a pedir el catalogo que efectivamente cambio. En el uso
       normal -que es que no cambio nada- el costo es esa unica consulta
       sobre seis tablas chicas, y ningun combo se vuelve a armar.

       CHECKSUM_AGG suma las firmas de todas las filas, asi que tambien
       detecta ediciones y bajas, no solo altas: si alguien le corrige el
       nombre a un proveedor, la firma cambia igual.
       ------------------------------------------------------------------ */
    public function firmas(){
        $partes = array();
        foreach (self::$defs as $nombre => $d) {
            $partes[] = "SELECT '{$nombre}' AS catalogo,
                                COUNT(*) AS filas,
                                ISNULL(CHECKSUM_AGG(CHECKSUM({$d['id']}, {$d['texto']})), 0) AS firma
                         FROM {$d['tabla']}";
        }

        $query = parent::Conexion()->prepare(implode(" UNION ALL ", $partes));
        $query->execute();

        $salida = array();
        foreach ($query->fetchAll(PDO::FETCH_ASSOC) as $f) {
            /* Como texto y no como numero: la firma es un identificador
               para comparar por igualdad, no un valor con el que se opere,
               y asi no depende de como serialice los enteros cada lado. */
            $salida[$f["catalogo"]] = $f["filas"] . ':' . $f["firma"];
        }
        return $salida;
    }
}

/* Pinta los <option> de una lista devuelta por Catalogos.
   $sel marca cual queda seleccionado (para cuando se edita un registro). */
if (!function_exists('opciones')) {
    function opciones($lista, $sel = ''){

        /* Catalogo vacio: se dice por que no hay nada para elegir.

           Why: antes el combo quedaba solo con el placeholder deshabilitado.
           El usuario veia una lista sin opciones, el `required` no lo dejaba
           guardar, y nada explicaba que faltaba cargar el catalogo. La opcion
           va deshabilitada para que no se pueda elegir ni pase la validacion. */
        if (empty($lista)) {
            echo '<option disabled>(no hay opciones cargadas)</option>';
            return;
        }

        /* EL VALOR QUE VIENE ELEGIDO AL ABRIR.

           Si quien llama no pidio ninguno ($sel vacio) y el catalogo trae
           una fila marcada como por_defecto, esa queda elegida. Es lo que
           hace que un almacen nuevo abra en "Activo" y una solicitud en
           "Borrador", en vez de en "Seleccione un estado".

           Gana por encima del placeholder sin tocar el HTML de las quince
           pantallas: cuando dos <option> tienen selected, el navegador se
           queda con el ULTIMO, y el placeholder se escribe antes que esto.

           El data-defecto queda en el HTML a proposito: es lo que lee
           estadoPorDefecto() en vistas/html/estado_defecto.js para volver a
           este valor cuando se aprieta "Nuevo". */
        $defecto = '';
        foreach ($lista as $row) {
            if (!empty($row["por_defecto"])) { $defecto = $row["id"]; break; }
        }

        foreach ($lista as $row) {
            $id  = htmlspecialchars($row["id"], ENT_QUOTES, 'UTF-8');
            $txt = htmlspecialchars($row["texto"], ENT_QUOTES, 'UTF-8');
            $esD = (!empty($row["por_defecto"]));
            $elegido = ($sel !== '' && $sel !== null)
                     ? ($row["id"] == $sel)
                     : ($defecto !== '' && $row["id"] == $defecto);
            echo '<option value="' . $id . '"'
               . ($esD ? ' data-defecto="1"' : '')
               . ($elegido ? ' selected' : '') . '>' . $txt . '</option>';
        }
    }
}
?>
