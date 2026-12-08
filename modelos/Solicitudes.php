<?php
    /* =====================================================================
       SOLICITUD DE COMPRA (SC)

       Copia de modelos/Compras.php. Las diferencias son las del negocio, no
       las del codigo:

       - se busca por numero_sc y no por el codigo interno, igual que Compras
         desde que la grilla dejo de mandar codigo_compras;
       - no hay precio, ni total, ni recalculo: una solicitud no tiene importe;
       - el detalle lleva unidad de medida por linea.

       Todo lo demas -ERRMODE_EXCEPTION, la conversion a UTF-8, el filtro por
       las dos claves al borrar una linea- esta por los mismos motivos que
       alla, que estan explicados en ese archivo.
       ===================================================================== */
    class Solicitudes extends Conectar{

        /* El listado de la grilla. Sale de dbo.campos, igual que el resto de
           los modulos: que columnas y en que orden se configura ahi, no aca. */
        /* FETCH_NUM y no FETCH_ASSOC, por el mismo motivo que en
           modelos/Compras.php: RESPONDIO es u3.nomusu y SOLICITANTE es
           u1.nomusu, o sea dos columnas llamadas 'nomusu' en la misma
           consulta. Con FETCH_ASSOC una pisa a la otra, la fila llega con una
           columna menos que los <th>, DataTables corta con "Requested unknown
           parameter" y el usuario ve "No se pudo cargar el listado". */
        public function get_sol(){
            $conectar=parent::Conexion();
            $sql="exec listar 'solicitudes_compra'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Baja de una solicitud. Que sea baja logica o borrado real lo decide
           la fila 'borrado_modo' de dbo.configuracion, no este PHP.

           ERRMODE_EXCEPTION: sin esto, un RAISERROR del procedimiento -"no
           tenes permiso", "la solicitud no existe"- se traga en silencio y el
           usuario ve "eliminado" sobre algo que sigue ahi. */
        public function eliminar_solicitud($UsuarioID,$codigo_solicitud){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec EliminarSolicitud ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_solicitud,PDO::PARAM_INT);
            $query->execute();
        }

        /* Alta y edicion de la cabecera. $codigo_solicitud en NULL = alta. */
        public function insert_solicitud($UsuarioID,$codigo_solicitud,$fecha,$fecha_requerida,$prioridad,$motivo,$codigo_almacen,$codesta){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec GuardarActualizarSolicitud ?,?,?,?,?,?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_solicitud);
            $query->bindValue(3,$fecha);
            $query->bindValue(4,$fecha_requerida);
            $query->bindValue(5,$prioridad);
            $query->bindValue(6,$motivo);
            $query->bindValue(7,$codigo_almacen);
            $query->bindValue(8,$codesta);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Alta y edicion de una linea del detalle. */
        public function insert_solicitud_detalle($UsuarioID,$codigo_detalle_solicitud,$codigo_solicitud,$codigo_producto,$cantidad,$codigo_unidad){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec GuardarActualizarSolicitudDetalle ?,?,?,?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_detalle_solicitud);
            $query->bindValue(3,$codigo_solicitud);
            $query->bindValue(4,$codigo_producto);
            $query->bindValue(5,$cantidad);
            $query->bindValue(6,$codigo_unidad);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* La cabecera de una solicitud, por NUMERO SC.

           numero_sc es VARCHAR(20) y trae valores como 'SC-000001': va con
           PARAM_STR. Con PARAM_INT -o con un (int) antes- llega 0 y el modal
           se abre vacio. El codigo interno sale de la fila que devuelve el
           procedimiento. */
        public function get_sol_x_numero($numero_sc){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_solicitud ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$numero_sc,PDO::PARAM_STR);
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

        /* Las lineas de una solicitud. */
        public function get_detalle_x_solicitud($codigo_solicitud){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_solicitud_detalle ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_solicitud,PDO::PARAM_INT);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        /* Borrar UNA linea. Las dos claves viajan al procedimiento: una linea
           solo se puede borrar desde la solicitud a la que pertenece.

           Devuelve cuantas filas se borraron, para distinguir "borre la
           linea" de "esa linea no era de esta solicitud". */
        public function eliminar_detalle_solicitud($codigo_solicitud,$codigo_detalle_solicitud){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec EliminarSolicitudDetalle ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_solicitud,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_detalle_solicitud,PDO::PARAM_INT);
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && isset($r["filas_borradas"])) ? (int)$r["filas_borradas"] : 0;
        }

        /* El nombre de un producto, para la celda Producto del detalle. */
        public function get_prod_x_id($codigo_producto){
            $conectar=parent::Conexion();
            $sql="select nombre from productos where codigo_producto=?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_producto);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }

        /* El numero de una solicitud a partir de su codigo interno.

           Lo necesita el enlace de la notificacion: la notificacion guarda el
           codigo -que es la clave real- y el modal abre por numero. Es un
           SELECT y no un procedimiento nuevo porque es una sola columna. */
        public function get_numero_x_codigo($codigo_solicitud){
            $conectar=parent::Conexion();
            $sql="SELECT numero_sc FROM dbo.Solicitudes_Compra WHERE codigo_solicitud = ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_solicitud,PDO::PARAM_INT);
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && isset($r["numero_sc"])) ? $r["numero_sc"] : null;
        }

        /* -----------------------------------------------------------------
           CIRCUITO DE APROBACION
           ----------------------------------------------------------------- */

        /* Manda la solicitud al circuito. El procedimiento arma una fila por
           cada nivel vigente, la deja parada en el primero y avisa al rol que
           le toca, todo en la misma transaccion. */
        public function enviar_aprobacion($UsuarioID,$codigo_solicitud){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec EnviarSolicitudAprobacion ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_solicitud,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Aprobar o rechazar el nivel en el que esta parada.

           Los controles de verdad -que quien responde tenga el rol del nivel,
           que nadie apruebe su propia solicitud, que un rechazo traiga
           motivo- estan en el procedimiento, no aca: el boton se puede
           esconder, el endpoint no. */
        public function responder_aprobacion($UsuarioID,$codigo_solicitud,$resultado,$comentario){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec ResponderSolicitudAprobacion ?,?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_solicitud,PDO::PARAM_INT);
            $query->bindValue(3,$resultado);
            $query->bindValue(4,$comentario);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* El historial: por donde paso, quien respondio y que dijo. */
        public function get_aprobaciones($codigo_solicitud){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_aprobaciones_solicitud ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_solicitud,PDO::PARAM_INT);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        /* El numero de la orden de compra que genero esta solicitud, o null
           si todavia no genero ninguna.

           Sirve para decidir si se muestra el boton "Generar orden de compra"
           y, si ya se genero, para decir cual es. La garantia de que no haya
           dos la da el indice unico filtrado de dbo.Compras, no esto.

           El try/catch cubre el rato en que generar_oc.sql todavia no se
           corrio: sin la columna codigo_solicitud, esto tira "nombre de
           columna no valido" y lo que corresponde es que el modal se abra
           igual, no que reviente. */
        public function get_oc_generada($codigo_solicitud){
            try {
                $conectar=parent::Conexion();
                $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

                $sql="SELECT TOP 1 numero_oc FROM dbo.Compras
                      WHERE codigo_solicitud = ? AND fecha_baja IS NULL";
                $query=$conectar->prepare($sql);
                $query->bindValue(1,$codigo_solicitud,PDO::PARAM_INT);
                $query->execute();

                $r = $query->fetch(PDO::FETCH_ASSOC);
                return (is_array($r) && isset($r["numero_oc"])) ? $r["numero_oc"] : null;

            } catch (Exception $e) {
                error_log('[solicitudes] get_oc_generada: ' . $e->getMessage());
                return null;
            }
        }

        /* Si este usuario es del departamento de compras.

           Es lo que decide si ve el boton "Generar orden de compra". La
           garantia NO es esta consulta: GuardarActualizarCompra vuelve a
           comprobar el rol antes de insertar, porque el endpoint se puede
           llamar a mano. Esto es la pantalla.

           Va por NOMBRE de rol y no por codigo: el codrol lo asigna un
           identity y cambia de una base a otra. Es el mismo criterio que usan
           los procedimientos. */
        public function es_de_compras($codusu){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="SELECT COUNT(*) AS tiene
                  FROM dbo.UsuariosRoles ur
                  JOIN dbo.Roles r ON r.codrol = ur.codrol
                  WHERE ur.codusu = ? AND r.nomrol = 'Compras'";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codusu,PDO::PARAM_INT);
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && (int)$r["tiene"] > 0);
        }

        /* Si a este usuario le toca responder esta solicitud ahora.

           Sirve para decidir si se muestran los botones. El procedimiento
           vuelve a comprobar lo mismo al responder: esto es la pantalla, no
           la seguridad.

           2026-09-20: la tabla se llama dbo.Aprobaciones y la fila se busca
           por (origen, codigo_origen). aprobaciones2.sql renombro
           Aprobaciones_Solicitud y esta consulta se quedo apuntando al nombre
           viejo, asi que fallaba SIEMPRE -sin ERRMODE_EXCEPTION, en silencio-
           y devolvia false: los botones Aprobar y Rechazar no aparecian nunca.
           Se le agrega el ERRMODE para que un error asi no se vuelva a tragar. */
        public function puede_responder($codusu,$codigo_solicitud){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="SELECT COUNT(*) AS puede
                  FROM dbo.Solicitudes_Compra s
                  JOIN dbo.Aprobaciones a
                    ON  a.origen           = 'SOLICITUD_COMPRA'
                    AND a.codigo_origen    = s.codigo_solicitud
                    AND a.intento          = s.intento_aprobacion
                    AND a.nivel            = s.nivel_actual
                    AND a.resultado        = 'PENDIENTE'
                  JOIN dbo.UsuariosRoles ur ON ur.codrol = a.codrol AND ur.codusu = ?
                  WHERE s.codigo_solicitud   = ?
                    AND s.estado_aprobacion  = 'EN_APROBACION'
                    AND s.codusu            <> ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codusu,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_solicitud,PDO::PARAM_INT);
            $query->bindValue(3,$codusu,PDO::PARAM_INT);
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && (int)$r["puede"] > 0);
        }

        /* Los textos vienen de SQL Server en Windows-1252 (la conexion no
           fija CharacterSet=UTF-8) y la pagina se sirve como UTF-8. Sin
           convertir, PHP ve la vocal acentuada como byte invalido y
           htmlspecialchars() la reemplaza por el caracter de reemplazo.

           mb_check_encoding primero: si el texto ya es UTF-8 valido se
           devuelve intacto. */
        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }
    }
?>
