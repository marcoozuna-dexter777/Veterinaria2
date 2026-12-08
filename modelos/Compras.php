<?php
    class Compras extends Conectar{
          /* FETCH_NUM y no FETCH_ASSOC. Why:

             `listar` arma el SELECT concatenando dbo.campos.nomcamp, y dos
             campos distintos pueden terminar con el MISMO nombre de columna:
             RESPONDIO es u3.nomusu y USUARIO es u1.nomusu, o sea que la
             consulta devuelve dos columnas llamadas 'nomusu'. SQL Server lo
             permite; PDO con FETCH_ASSOC no: la segunda pisa a la primera y
             la fila llega con UNA columna menos que los <th> del encabezado.

             DataTables mapea aaData por POSICION, asi que la ultima columna
             se queda sin dato y corta con "Requested unknown parameter". El
             errMode de funciones_compras.js lo muestra como "No se pudo
             cargar el listado / respuesta que no se pudo interpretar", que es
             el cartel que se veia en pantalla.

             Con FETCH_NUM las filas vienen indexadas por posicion -que es
             justo lo que necesita el controlador, que hace $sub_array[]=$valor-
             y ninguna columna se pierde. Este metodo lo usa UNICAMENTE
             controladores/compras.php?op=listar, nadie lee estas filas por
             nombre. */
          public function get_comp(){
            $conectar=parent::Conexion();
            $sql="exec listar 'Compras'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
             }
             
        /* =================================================================
           BORRAR UNA COMPRA

           Esto ANTES se llamaba eliminar_ciu($UsuarioID, $codciu) y hacia:

               $sql = "exec EliminarCiudad ?,?";

           EliminarCiudad termina en "DELETE FROM ciudad WHERE codciu = @CodCiu".

           O sea que este metodo, en el modelo de Compras, borraba una CIUDAD.
           Si el boton Eliminar de la grilla hubiera estado activo, apretarlo
           sobre la compra 21 borraba la ciudad 21. Por eso en el controlador
           las dos lineas de los botones estaban comentadas, junto con un
           $row["codciu"] que en Compras tampoco existe: era codigo copiado
           del modulo Ciudad que nunca se adapto.

           EliminarCompra no existia; se crea en configuracion_y_borrado.sql.
           Que hace -baja logica o borrado real- lo decide la fila
           'borrado_modo' de dbo.configuracion, no este PHP.

           ERRMODE_EXCEPTION: sin esto, un RAISERROR del procedimiento -"no
           tenes permiso", "la compra no existe"- se tragaba en silencio.
           execute() devolvia false, el controlador no se enteraba, y el
           usuario veia "Registro eliminado" sobre algo que seguia ahi.
           ================================================================= */
        public function eliminar_compra($UsuarioID,$codigo_compra)
          {
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec EliminarCompra ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_compra,PDO::PARAM_INT);
            $query->execute();
        }
        
        /* Se saco $coddep. El deposito y el almacen eran dos listas de
           lugares sin ninguna relacion entre si -deposito tenia Asuncion y
           CDE, almacenes tenia San Lorenzo, San Antonio y Nemby-, asi que
           nada impedia guardar una compra con un deposito y un almacen que
           se contradicen. Queda solo el almacen, que es el mas especifico.
           El procedimiento tambien perdio ese parametro: son 8.

           2026-09-20: son 9. El ultimo es $codigo_solicitud, la SC de la que
           salio esta orden; NULL cuando la compra se cargo directo, que es lo
           normal. El procedimiento solo lo guarda en el ALTA, y ahi comprueba
           que la solicitud exista, este APROBADA y no haya generado otra
           orden. Los avisos vienen de alla, no de aca.

           ERRMODE_EXCEPTION: esos RAISERROR -"Esa solicitud ya genero una
           orden de compra"- tienen que llegar al controlador. Sin esto
           execute() devuelve false, el controlador no se entera y el usuario
           ve "guardada" sobre algo que no se guardo. */
        public function insert_compras($UsuarioID,$codigo_compras,$fecha,$codprov,$codigo_almacen,$codesta,$codigo_tipo_de_monedas,$codigo_centro_costo,$codigo_solicitud=null){
    $conectar=parent::conexion();
    $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

    $sql="exec GuardarActualizarCompra ?,?,?,?,?,?,?,?,?";
    $query=$conectar->prepare($sql);
    $query->bindValue(1,$UsuarioID);
    $query->bindValue(2,$codigo_compras);
    $query->bindValue(3,$fecha);
    $query->bindValue(4,$codprov);
    $query->bindValue(5,$codigo_almacen);
    $query->bindValue(6,$codesta);
    $query->bindValue(7,$codigo_tipo_de_monedas);
    $query->bindValue(8,$codigo_centro_costo);

    if ($codigo_solicitud === null || $codigo_solicitud === '') {
        $query->bindValue(9,null,PDO::PARAM_NULL);
    } else {
        $query->bindValue(9,(int)$codigo_solicitud,PDO::PARAM_INT);
    }

    $query->execute();
    return $query->fetch(PDO::FETCH_ASSOC);
}

        /* De que solicitud salio esta orden. Devuelve null si salio de
           ninguna, que es el caso normal.

           Es un SELECT y no una columna mas en buscar_compra: agregarle un
           JOIN a ese procedimiento le cambia la forma de la respuesta a todo
           lo que ya lo usa, para un dato que solo alimenta un cartelito.

           El try/catch cubre el rato en que generar_oc.sql todavia no se
           corrio: sin la columna, esto tira "nombre de columna no valido" y
           lo que corresponde es no mostrar el aviso, no romper el modal. */
        public function get_solicitud_origen($codigo_compras){
    try {
        $conectar=parent::conexion();
        $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

        $sql="SELECT c.codigo_solicitud, s.numero_sc
              FROM dbo.Compras c
              LEFT JOIN dbo.Solicitudes_Compra s ON s.codigo_solicitud = c.codigo_solicitud
              WHERE c.codigo_compras = ?";
        $query=$conectar->prepare($sql);
        $query->bindValue(1,$codigo_compras,PDO::PARAM_INT);
        $query->execute();

        $r = $query->fetch(PDO::FETCH_ASSOC);
        return (is_array($r) && $r["codigo_solicitud"] !== null) ? $r : null;

    } catch (Exception $e) {
        error_log('[compras] get_solicitud_origen: ' . $e->getMessage());
        return null;
    }
}
         public function insert_compras_detalles($UsuarioID,$codigo_detalle_compra,$codigo_compras,$codigo_producto,$cantidad,$precio){
    $conectar=parent::conexion();
    $sql="exec GuardarActualizarCompraDetalle ?,?,?,?,?,?";
    $query=$conectar->prepare($sql);
    $query->bindValue(1,$UsuarioID);
    $query->bindValue(2,$codigo_detalle_compra);
    $query->bindValue(3,$codigo_compras);
    $query->bindValue(4,$codigo_producto);
    $query->bindValue(5,$cantidad);
    $query->bindValue(6,$precio);
    $query->execute();
    return $query->fetch(PDO::FETCH_ASSOC);
}
        
        /* La cabecera de una compra.

           Why: esto era un SELECT escrito aca adentro. Lo puse yo cuando
           buscar_comp dejo de servir, y no correspondia decidirlo sin
           preguntar. Ahora llama a buscar_compra, que es nuevo y hace
           exactamente esto mismo pero del lado de la base.

           buscar_comp sigue existiendo y no se toca. No sirve para el modal
           por dos motivos: trae los joins del detalle, asi que devuelve una
           fila POR CADA LINEA de la compra; y usa INNER con centro_costo,
           que admite NULL, asi que una compra sin centro de costo
           desaparecia entera y el modal se abria en blanco.

           ERRMODE_EXCEPTION: sin esto, un fallo devolvia un array vacio y el
           modal se abria mudo, sin ningun aviso.

           2026-09-17: buscar_compra busca por NUMERO_OC, no por
           codigo_compras. Es lo que corresponde ahora que la grilla ya no
           trae codigo_compras -tiene estado='NO'- y el enlace de cada fila
           lleva el numero de OC. El codigo_compras sale de la fila que
           devuelve el procedimiento, que si lo selecciona, y es el que se
           usa despues para el detalle, para guardar y para eliminar.

           numero_oc es VARCHAR(20) y trae valores como 'OC-000022', asi que
           va como PARAM_STR. Con PARAM_INT -o con un (int) antes- llega 0 y
           no encuentra nada. */
        public function get_comp_x_id($numero_oc){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_compra ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$numero_oc,PDO::PARAM_STR);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);

            /* Los textos llegan en Windows-1252 y la pagina es UTF-8: sin
               convertir, un almacen con tilde sale con el caracter de
               reemplazo. */
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

         public function get_prod_x_id($codigo_producto){
            $conectar=parent::Conexion();
            $sql="select nombre from productos where codigo_producto=?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_producto);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }

        /* Borra una linea del detalle.

           Why: el boton "Eliminar filas" solo la sacaba de la grilla; seguia en
           la base y reaparecia al reabrir la compra.

           El AND codigo_compras del WHERE no es decorativo: sin el, alguien que
           edite el hidden del formulario podria borrar una linea de OTRA compra
           mandando un id cualquiera. Con el, el borrado solo alcanza a lineas de
           la compra que se esta editando.

           Va por SQL directo y no por un SP porque no existe un
           EliminarCompraDetalle. Si mas adelante se crea, este metodo pasa a
           llamarlo y el controlador no se entera. */
        /* Borra UNA linea del detalle.

           Devuelve cuantas filas se borraron, igual que antes: el
           procedimiento termina en SELECT @@ROWCOUNT. Sirve para distinguir
           "borre la linea" de "esa linea no era de esta compra" -las dos
           claves van en el WHERE, del lado de la base-. */
        public function eliminar_detalle_compra($codigo_compra,$codigo_detalle_compra){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec EliminarCompraDetalle ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_compra,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_detalle_compra,PDO::PARAM_INT);
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && isset($r["filas_borradas"])) ? (int)$r["filas_borradas"] : 0;
        }

        /* Recalcula Compras.total_compras sumando el detalle.

           Why: normalmente lo hace GuardarActualizarCompraDetalle al final. Pero
           si el usuario solo borro lineas y no quedo ninguna por guardar, ese SP
           no se llama ni una vez y el total quedaria con el valor viejo.
           ISNULL para que una compra sin lineas quede en 0 y no en NULL. */
        /* Recalcula el total sumando el detalle. Antes era un UPDATE escrito
           aca adentro.

           El total se calcula del lado de la base y NO se toma del
           formulario: un total que llega desde el navegador es un dato que
           el usuario puede cambiar. */
        public function recalcular_total_compra($codigo_compra){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec RecalcularTotalCompra ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_compra,PDO::PARAM_INT);
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && isset($r["total_compras"])) ? $r["total_compras"] : null;
        }

        /* get_cabeceras() se borro.

           Llamaba al procedimiento buscar_cabeceras, que ademas de estado='SI'
           filtraba visible='SI'. visible NO decide si la columna se ve en la
           grilla -decide si el campo aparece en Insertar Campos-, asi que
           NUMERO OC, que tiene visible='NO' justamente para que no se pueda
           sacar desde ahi, se caia del thead mientras su columna de datos
           llegaba igual: los titulos salian corridos una posicion.

           Los <th> los arma ahora vistas/html/cabeceras.php (cabeceras_th),
           que es el unico lugar donde se decide que columnas salen y en que
           orden, con el mismo criterio que usa `listar` para las celdas. */

        /* Los textos vienen de SQL Server en Windows-1252 (la conexion no fija
           CharacterSet=UTF-8) y la pagina se sirve como UTF-8. Sin convertir,
           PHP 8.1 ve la 'O' acentuada como byte invalido y htmlspecialchars()
           la reemplaza por el caracter de reemplazo: la cabecera llegaba al
           DOM como "C?DIGO COMPRAS".

           No era solo un problema visual: el filtro le manda al procedimiento
           el texto de la cabecera tal como esta en el DOM, y con el caracter
           roto dbo.campos.nomcampver nunca coincidia, asi que filtrar_todo1
           devolvia cero filas sin ningun error.

           mb_check_encoding primero: si el texto ya es UTF-8 valido se
           devuelve intacto, asi la funcion es inofensiva si algun dia la
           conexion pasa a UTF-8. */
        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }

        /* get_auditoria() se borro: los cinco sellos ahora vienen en la
           misma consulta de get_comp_x_id(). Eran dos viajes a la base para
           leer una sola compra. */

        /* Las lineas de una compra. Antes era un SELECT escrito aca. */
        public function get_detalle_x_compra($codigo_compra){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_compra_detalle ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_compra,PDO::PARAM_INT);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        /* =================================================================
           CIRCUITO DE APROBACION DE LA ORDEN DE COMPRA

           Es el MISMO circuito de las solicitudes. aprobaciones2.sql dejo los
           procedimientos genericos con un @origen: 'SOLICITUD_COMPRA' o
           'COMPRA'. Aca se los llama con 'COMPRA' y nada mas; no hay un
           EnviarCompraAprobacion ni hace falta.

           Los niveles tambien son los mismos: dbo.Niveles_Aprobacion es una
           sola lista -Jefe de Area, despues Gerencia- y vale para los dos
           documentos. Marco lo eligio asi el 2026-09-20, sabiendo que una
           orden nacida de una solicitud ya aprobada vuelve a recorrer esos
           mismos dos niveles.

           Todo esto es copia de modelos/Solicitudes.php y esta por los mismos
           motivos, que estan explicados alla.
           ================================================================= */

        /* La RECEPCION de esta orden: en que punto esta, que recepciones
           tiene y si el que mira puede registrar una nueva.

           Todo en un try/catch: mientras conexion/recepcion.sql no este
           corrido, la columna estado_recepcion y el procedimiento no existen,
           y lo que corresponde es que el modal de la OC se abra igual, sin
           esta parte.

           puede_recibir mira el permiso Guardar SOBRE LA PANTALLA de
           recepcion (PermisosRoles.codsubmod). Los procedimientos no filtran
           por pantalla -ver el hallazgo de permisos globales-, pero para
           decidir si se muestra un boton es el criterio correcto. */
        public function get_info_recepcion($codigo_compra, $codusu){
            $vacio = array("estado_recepcion" => null, "recepciones" => array(), "puede_recibir" => false);
            try {
                $conectar=parent::Conexion();
                $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

                $q=$conectar->prepare("SELECT ISNULL(estado_recepcion, 'PENDIENTE') AS e FROM dbo.Compras WHERE codigo_compras = ?");
                $q->bindValue(1,$codigo_compra,PDO::PARAM_INT);
                $q->execute();
                $r = $q->fetch(PDO::FETCH_ASSOC);
                $estado = is_array($r) ? $r["e"] : null;

                $q=$conectar->prepare("exec buscar_recepciones_de_compra ?");
                $q->bindValue(1,$codigo_compra,PDO::PARAM_INT);
                $q->execute();
                $recepciones = $q->fetchAll(PDO::FETCH_ASSOC);
                foreach ($recepciones as $i => $fila) {
                    foreach ($fila as $k => $v) { $recepciones[$i][$k] = $this->a_utf8($v); }
                }

                $q=$conectar->prepare("SELECT COUNT(*) AS n
                                       FROM dbo.UsuariosRoles ur
                                       JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol AND pr.estado = 'SI'
                                       JOIN dbo.Permisos p       ON p.codper = pr.codper AND p.nomper = 'Guardar'
                                       JOIN dbo.Submodulos s     ON s.codsubmod = pr.codsubmod
                                       WHERE ur.codusu = ? AND s.nomsubmod = 'Recepcion de Mercaderias'");
                $q->bindValue(1,$codusu,PDO::PARAM_INT);
                $q->execute();
                $n = $q->fetch(PDO::FETCH_ASSOC);

                return array(
                    "estado_recepcion" => $estado,
                    "recepciones"      => $recepciones,
                    "puede_recibir"    => (is_array($n) && (int)$n["n"] > 0)
                );
            } catch (Exception $e) {
                error_log('[compras] get_info_recepcion: ' . $e->getMessage());
                return $vacio;
            }
        }

        /* El numero de una orden a partir de su codigo interno.

           Lo necesita el enlace de la notificacion: la notificacion guarda el
           codigo -que es la clave real- y el modal abre por numero. Es un
           SELECT y no un procedimiento nuevo porque es una sola columna.
           Si falla devuelve null y el modal avisa que no encontro la orden. */
        public function get_numero_x_codigo($codigo_compra){
            try {
                $conectar=parent::Conexion();
                $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

                $sql="SELECT numero_oc FROM dbo.Compras WHERE codigo_compras = ?";
                $query=$conectar->prepare($sql);
                $query->bindValue(1,$codigo_compra,PDO::PARAM_INT);
                $query->execute();

                $r = $query->fetch(PDO::FETCH_ASSOC);
                return (is_array($r) && isset($r["numero_oc"])) ? $r["numero_oc"] : null;
            } catch (Exception $e) {
                error_log('[compras] get_numero_x_codigo: ' . $e->getMessage());
                return null;
            }
        }

        /* Manda la compra al circuito. El procedimiento arma una fila por
           cada nivel vigente, la deja parada en el primero y avisa al rol que
           le toca, todo en la misma transaccion. */
        public function enviar_aprobacion($UsuarioID,$codigo_compra){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec EnviarAprobacion ?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,'COMPRA',PDO::PARAM_STR);
            $query->bindValue(3,$codigo_compra,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Aprobar o rechazar el nivel en el que esta parada.

           Los controles de verdad -que quien responde tenga el rol del nivel,
           que nadie apruebe su propia compra, que un rechazo traiga motivo-
           estan en el procedimiento, no aca: el boton se puede esconder, el
           endpoint no. */
        public function responder_aprobacion($UsuarioID,$codigo_compra,$resultado,$comentario){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec ResponderAprobacion ?,?,?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,'COMPRA',PDO::PARAM_STR);
            $query->bindValue(3,$codigo_compra,PDO::PARAM_INT);
            $query->bindValue(4,$resultado,PDO::PARAM_STR);
            $query->bindValue(5,$comentario);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* El historial: por donde paso, quien respondio y que dijo. */
        public function get_aprobaciones($codigo_compra){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_aprobaciones ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,'COMPRA',PDO::PARAM_STR);
            $query->bindValue(2,$codigo_compra,PDO::PARAM_INT);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        /* Si a este usuario le toca responder esta compra ahora, Y POR QUE NO.

           Sirve para decidir si se muestran los botones. ResponderAprobacion
           vuelve a comprobar lo mismo al responder: esto es la pantalla, no
           la seguridad.

           Why devuelve tambien el motivo: antes devolvia solo true/false y el
           JS hacia $('#btnaprobar').hide(). El que no podia aprobar no veia
           ningun error, veia una pantalla sin botones, y no habia forma de
           saber si era un permiso, un bug o que la compra ya estaba aprobada.
           Marco se quedo un rato buscando el boton de aprobar la OC-001001,
           que era suya y por eso no podia firmarla.

           Las dos preguntas del fondo -hay alguien con el rol que no sea el
           que cargo, y hay suplente que sirva- las contestan
           dbo.HayAprobadorPropio y dbo.SuplenteDeNivel, las mismas que usan
           EnviarAprobacion y ResponderAprobacion. Copiarlas aca en SQL suelto
           seria tener la misma regla escrita en tres lados, que es como se
           llega a que la pantalla diga una cosa y la base otra.

           Necesita conexion/suplente_aprobacion.sql corrido. */
        public function estado_respuesta($codusu,$codigo_compra){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="SELECT TOP 1
                         a.nivel,
                         a.nomnivel,
                         creador    = c.codusu,
                         tiene_rol  = CASE WHEN EXISTS (SELECT 1 FROM dbo.UsuariosRoles ur
                                                        WHERE ur.codrol = a.codrol AND ur.codusu = :u1)
                                           THEN 1 ELSE 0 END,
                         hay_propio = dbo.HayAprobadorPropio(a.codrol, c.codusu),
                         suplente   = dbo.SuplenteDeNivel(a.nivel, c.codusu)
                  FROM dbo.Compras c
                  JOIN dbo.Aprobaciones a
                    ON  a.origen        = 'COMPRA'
                    AND a.codigo_origen = c.codigo_compras
                    AND a.intento       = c.intento_aprobacion
                    AND a.nivel         = c.nivel_actual
                    AND a.resultado     = 'PENDIENTE'
                  WHERE c.codigo_compras    = :compra
                    AND c.estado_aprobacion = 'EN_APROBACION'";
            $query=$conectar->prepare($sql);
            $query->bindValue(':u1',$codusu,PDO::PARAM_INT);
            $query->bindValue(':compra',$codigo_compra,PDO::PARAM_INT);
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);

            /* No hay nivel pendiente: la compra no esta esperando a nadie.
               No es un "no podes", asi que no se explica nada. */
            if (!is_array($r) || $r === false) {
                return array("puede" => false, "motivo" => null);
            }

            $es_mia     = ((int)$r["creador"]    === (int)$codusu);
            $tiene_rol  = ((int)$r["tiene_rol"]  === 1);
            $hay_propio = ((int)$r["hay_propio"] === 1);
            $suplente   = $r["suplente"] === null ? null : (int)$r["suplente"];
            $nivel      = $r["nomnivel"];

            /* Nadie firma lo que cargo, ni siquiera siendo el suplente. */
            if ($es_mia) {
                return array("puede" => false,
                             "motivo" => "No podés aprobar esta compra: la cargaste vos.");
            }

            if ($tiene_rol) { return array("puede" => true, "motivo" => null); }

            /* El suplente solo entra cuando no queda nadie con el rol. */
            if (!$hay_propio && $suplente !== null && $suplente === (int)$codusu) {
                return array("puede" => true, "motivo" => null);
            }

            if (!$hay_propio && $suplente === null) {
                return array("puede" => false,
                             "motivo" => "El nivel \"" . $nivel . "\" se quedó sin nadie que pueda "
                                       . "aprobarlo: el único con ese rol es quien cargó la compra "
                                       . "y el nivel no tiene suplente cargado.");
            }

            return array("puede" => false,
                         "motivo" => "Este nivel lo aprueba \"" . $nivel . "\", y no tenés ese rol.");
        }

        /* Se mantiene para quien solo necesite el si o el no. */
        public function puede_responder($codusu,$codigo_compra){
            $e = $this->estado_respuesta($codusu,$codigo_compra);
            return $e["puede"] === true;
        }


        /* =================================================================
           SI LOS PRECIOS DE LA COMPRA LLEVAN IVA

           El mismo precio se usa para dos cosas que necesitan respuestas
           opuestas: el COSTO DE STOCK, que tiene que ser NETO porque el IVA
           credito se recupera y no es costo de la mercaderia; y el TOTAL
           PROPUESTO DE LA FACTURA, que tiene que ser CON IVA porque el
           total del papel paraguayo lo incluye.

           Antes no se guardaba en ningun lado, asi que uno de los dos
           estaba mal siempre y ninguno de los dos avisaba.

           Va en su propio procedimiento y no adentro de
           GuardarActualizarCompra: ese es largo, y reescribirlo entero para
           agregar una columna es la forma tipica de borrar sin querer un
           arreglo ajeno.
           ================================================================= */
        public function fijar_precios_con_iva($codigo_compras, $precios_con_iva){
            $conectar=parent::conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec FijarPreciosConIvaCompra ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,(int)$codigo_compras,PDO::PARAM_INT);
            $query->bindValue(2,$precios_con_iva ? 1 : 0,PDO::PARAM_INT);
            $query->execute();
        }

        /* Se lee con una consulta propia y no agregando la columna a
           buscar_compra: ese procedimiento lo comparten varias pantallas, y
           tocarlo por un campo nuevo es mover algo que hoy funciona. */
        public function get_precios_con_iva($codigo_compras){
            $conectar=parent::conexion();
            $sql="SELECT precios_con_iva FROM dbo.Compras WHERE codigo_compras = ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,(int)$codigo_compras,PDO::PARAM_INT);
            $query->execute();
            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && (int)$r["precios_con_iva"] === 1) ? 1 : 0;
        }

    }
?>

