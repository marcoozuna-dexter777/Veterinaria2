<?php
    /* =====================================================================
       IMAGENES: la foto de cada usuario y el logo de la veterinaria

       En la base solo esta el NOMBRE del archivo; los archivos viven en
       Veterinaria2\archivos\. El porque esta escrito en conexion/imagenes.sql.

       Esta clase la usan dos tipos de cliente muy distintos:

         - controladores/imagenes.php, cuando alguien sube o quita una
           imagen;
         - vistas/html/imagenes_comunes.php, que la lee en CADA pantalla
           para dibujar la barra de arriba y el menu.

       Por el segundo, las lecturas estan pensadas para que no cuesten: hay
       UNA consulta por pedido, memorizada, en vez de una por cada lugar que
       pregunte.
       ===================================================================== */
    class Imagenes extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* -----------------------------------------------------------------
           LA FOTO DE UN USUARIO
           ----------------------------------------------------------------- */

        /* $archivo en null borra la foto. Devuelve tambien cual era la
           anterior, para que el controlador la borre del disco. */
        public function guardar_foto($codusu, $archivo){
            $query = $this->db()->prepare(
                "exec GuardarFotoUsuario @codusu = ?, @archivo = ?");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->bindValue(2, $archivo,
                              $archivo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        public function get_foto($codusu){
            $query = $this->db()->prepare(
                "SELECT foto FROM dbo.Usuarios WHERE codusu = ?");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f && $f["foto"] !== null && $f["foto"] !== '' ? $f["foto"] : null;
        }

        /* -----------------------------------------------------------------
           EL LOGO

           Vive en dbo.Configuracion como cualquier otro ajuste, con la clave
           'clinica_logo'. Se usa UPDATE y no un INSERT: la clave la crea
           conexion/imagenes.sql, que es la regla que ya tiene esa tabla -la
           pantalla de Configuracion nunca inventa claves-.
           ----------------------------------------------------------------- */
        public function get_logo(){
            $query = $this->db()->prepare(
                "SELECT valor FROM dbo.Configuracion WHERE clave = 'clinica_logo'");
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f && $f["valor"] !== null && $f["valor"] !== '' ? $f["valor"] : null;
        }

        public function guardar_logo($archivo){
            $query = $this->db()->prepare(
                "UPDATE dbo.Configuracion SET valor = ? WHERE clave = 'clinica_logo'");
            $query->bindValue(1, (string)$archivo, PDO::PARAM_STR);
            $query->execute();
            return $query->rowCount();
        }

        /* -----------------------------------------------------------------
           QUIEN PUEDE TOCAR EL LOGO

           La misma regla que el resto de la pantalla de Configuracion: no se
           inventa un permiso nuevo para esto. dbo.PuedeEnPantalla es la
           funcion que usa todo el sistema.
           ----------------------------------------------------------------- */
        public function puede_configurar($codusu){
            $query = $this->db()->prepare(
                "SELECT dbo.PuedeEnPantalla(?, '../configuracion/', 'Actualizar') AS puede");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f && (int)$f["puede"] === 1;
        }

        /* -----------------------------------------------------------------
           LO QUE NECESITA CADA PANTALLA PARA DIBUJARSE

           La foto del usuario y el logo, en UNA sola consulta. Las 51
           pantallas llaman a esto en cada carga a traves de
           vistas/html/imagenes_comunes.php: dos consultas separadas serian
           dos viajes a SQL Server por pantalla, para traer dos textos
           cortos.
           ----------------------------------------------------------------- */
        public function get_imagenes_de_pantalla($codusu){
            $query = $this->db()->prepare(
                "SELECT
                    (SELECT foto  FROM dbo.Usuarios      WHERE codusu = ?)            AS foto,
                    (SELECT valor FROM dbo.Configuracion WHERE clave  = 'clinica_logo') AS logo");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);

            return array(
                "foto" => ($f && $f["foto"] !== null && $f["foto"] !== '') ? $f["foto"] : null,
                "logo" => ($f && $f["logo"] !== null && $f["logo"] !== '') ? $f["logo"] : null);
        }
    }
?>
