<?php
    /* =====================================================================
       NOTIFICACIONES

       Una notificacion va a un ROL o a una PERSONA, nunca a los dos:

       - a un rol, cuando cualquiera de ese grupo puede responder (una
         solicitud que espera aprobacion). Mandarsela a uno solo dejaria al
         resto del equipo sin enterarse;
       - a una persona, cuando el destinatario es uno solo (al solicitante,
         cuando le aprueban o le rechazan la solicitud).

       Quien las crea es SQL Server, dentro de los procedimientos de
       aprobacion: asi la notificacion y el cambio de estado entran en la
       misma transaccion y no puede pasar que una solicitud avance sin avisar,
       ni que avise sin haber avanzado.
       ===================================================================== */
    class Notificaciones extends Conectar{

        /* Las ultimas del usuario: las suyas y las de sus roles. */
        public function get_notificaciones($codusu, $solo_sin_leer = 0){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_notificaciones ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codusu,PDO::PARAM_INT);
            $query->bindValue(2,$solo_sin_leer,PDO::PARAM_INT);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);

            /* Los textos llegan en Windows-1252 y la pagina es UTF-8. */
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        /* Cuantas sin leer: es lo unico que necesita el numerito rojo de la
           campana, y se pide mucho mas seguido que la lista. */
        public function contar_sin_leer($codusu){
            $conectar=parent::Conexion();
            $sql="SELECT COUNT(*) AS sin_leer
                  FROM dbo.Notificaciones n
                  WHERE n.leida = 0
                    AND (n.codusu = ?
                         OR n.codrol IN (SELECT codrol FROM dbo.UsuariosRoles WHERE codusu = ?))";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codusu,PDO::PARAM_INT);
            $query->bindValue(2,$codusu,PDO::PARAM_INT);
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && isset($r["sin_leer"])) ? (int)$r["sin_leer"] : 0;
        }

        /* $codigo en NULL marca todas las del usuario.

           El procedimiento filtra ademas por destinatario, asi que un codigo
           de notificacion ajeno no marca nada. */
        public function marcar_leida($codusu, $codigo = null){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec MarcarNotificacionLeida ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codusu,PDO::PARAM_INT);
            if ($codigo === null) { $query->bindValue(2,null,PDO::PARAM_NULL); }
            else                  { $query->bindValue(2,$codigo,PDO::PARAM_INT); }
            $query->execute();

            $r = $query->fetch(PDO::FETCH_ASSOC);
            return (is_array($r) && isset($r["marcadas"])) ? (int)$r["marcadas"] : 0;
        }

        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }
    }
?>
