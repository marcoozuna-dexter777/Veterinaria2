<?php
    class Menu extends Conectar{

		     public function get_menu_x_codusu($codusu){
            $conectar=parent::Conexion();
            /* EL ORDEN DEL MENU SALE DE ACA.

               Antes esta consulta no tenia ORDER BY, asi que el menu salia en
               el orden que se le ocurriera a SQL Server -alfabetico por
               casualidad, no por decision-. Resultado: "Registrar Venta", que
               se usa cien veces por dia, quedaba en el medio de la lista,
               despues de "Notas de Remision".

               Ahora Modulos y Submodulos tienen una columna "orden" y se
               ordena por ella. La pone conexion/menu_orden.sql.

               ISNULL(..., 99): una pantalla nueva a la que nadie le puso
               orden va al final de su modulo, no al principio ni en un lugar
               al azar. Y el desempate por nombre deja el orden estable aunque
               dos pantallas compartan numero.

               Las columnas de orden van tambien en el SELECT porque hay un
               DISTINCT: SQL Server no deja ordenar por una columna que no
               este seleccionada cuando se usa DISTINCT. */
            /* "grupo" e "icono" son de 2026-12-07.

               grupo: el tercer nivel del menu. NULL significa que la pantalla
               cuelga derecho del modulo; con texto, cuelga de un desplegable
               con ese nombre -"Configuracion contable", "Ubicaciones"-. Lo
               pone conexion/menu_reorganizado.sql.

               icono: hasta ahora menu.php dibujaba ri-honour-line fijo para
               los ocho modulos, asi que el icono no distinguia ninguno del
               otro y el ojo terminaba leyendo siempre el texto.

               ISNULL(icono, 'ri-honour-line'): un modulo nuevo al que nadie
               le puso icono sigue saliendo como salian todos antes, en vez
               de quedarse sin nada. */
            $sql="SELECT DISTINCT dbo.Modulos.nommod, dbo.Submodulos.nomsubmod, dbo.Submodulos.url_menu, dbo.Submodulos.icono_menu,
                  grupo = dbo.Submodulos.grupo,
                  icono_modulo = ISNULL(dbo.Modulos.icono, 'ri-honour-line'),
                  orden_modulo = ISNULL(dbo.Modulos.orden, 99),
                  orden_pantalla = ISNULL(dbo.Submodulos.orden, 99)
FROM     dbo.Modulos INNER JOIN
                  dbo.Submodulos ON dbo.Modulos.codmod = dbo.Submodulos.codmod INNER JOIN
                  dbo.PermisosRoles ON dbo.Submodulos.codsubmod = dbo.PermisosRoles.codsubmod INNER JOIN
                  dbo.UsuariosRoles INNER JOIN
                  dbo.Usuarios ON dbo.UsuariosRoles.codusu = dbo.Usuarios.codusu INNER JOIN
                  dbo.Roles ON dbo.UsuariosRoles.codrol = dbo.Roles.codrol ON dbo.PermisosRoles.codrol = dbo.Roles.codrol
WHERE  (dbo.Usuarios.codusu = ?) AND (dbo.PermisosRoles.estado = 'SI') AND (dbo.PermisosRoles.codper = 1)
ORDER BY orden_modulo, dbo.Modulos.nommod, orden_pantalla, dbo.Submodulos.nomsubmod";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codusu);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }
//        public function insert_menu($men_ruta,$men_icon,$men_nom){
//            $conectar= parent::conexion();
//            parent::set_names();
//            $sql="INSERT INTO tm_menu VALUES(null,?,?,?,1)";
//            $sql=$conectar->prepare($sql);
//            $sql->bindValue(1, $men_ruta);
//            $sql->bindValue(2, $men_icon);
//            $sql->bindValue(3, $men_nom);
//			$sql->execute();
//        }
//
//        public function update_menu($men_id,$men_ruta,$men_icon,$men_nom){
//            $conectar= parent::conexion();
//            parent::set_names();
//            $sql="UPDATE tm_menu SET
//                men_ruta=?,
//                men_icon=?,
//                men_nom=?
//                WHERE
//                men_id=?";
//            $sql=$conectar->prepare($sql);
//            $sql->bindValue(1, $men_ruta);
//            $sql->bindValue(2, $men_icon);
//            $sql->bindValue(3, $men_nom);
//            $sql->bindValue(4, $men_id);
//			$sql->execute();
//        }
//
//        public function delete_menu($men_id){
//            $conectar= parent::conexion();
//            parent::set_names();
//            $sql="UPDATE tm_menu SET est=0 WHERE men_id=?";
//            $sql=$conectar->prepare($sql);
//            $sql->bindValue(1, $men_id);
//			$sql->execute();
//        }
//
//        public function get_menu_x_id($men_id){
//            $conectar= parent::conexion();
//            parent::set_names();
//            $sql="SELECT * FROM tm_menu WHERE men_id=?";
//            $sql=$conectar->prepare($sql);
//            $sql->bindValue(1, $men_id);
//			$sql->execute();
//			return $resultado=$sql->fetchAll();
//        }

    }
  ?>