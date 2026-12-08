<?php

class Funciones1 extends Conectar{

   /* $codusu y $fijado son nuevos.

      codusu: hasta ahora el filtro se guardaba sin dueno, asi que el que
      ponia uno se lo aplicaba a todos los que estuvieran usando el sistema.
      Lo pone el controlador desde $_SESSION, NUNCA desde el POST: si viniera
      del formulario, cualquiera podria mandar el codigo de otro y escribirle
      el filtro.

      fijado: si esta en 1, el boton "Borrar Filtro" no lo saca.

      El valor por defecto 0 NO es descuido: los otros 12 pares de endpoints
      de funciones2.php (filtrar1..filtrar12, borrar1..borrar12), que son los
      de los demas modulos, siguen llamando con la firma vieja. Con el 0 no se
      rompen: sus filtros quedan como estaban, en una bolsa comun, que es
      exactamente lo que hacian antes. Migrar cada uno es agregarle
      usuario_de_sesion() a la llamada, una linea, cuando le toque el turno a
      ese modulo. */
   public function filtrar($tabla,$nombrecampos,$filtro,$valor,$valor2,$orden,$tipo,$codusu=0,$fijado=0){
    $conectar = parent::Conexion();
    $sql = "exec filtrar_todo1 ?,?,?,?,?,?,?,?,?";
    $query = $conectar->prepare($sql);

    $query->bindValue(1,$tabla);
    $query->bindValue(2,$nombrecampos);
    $query->bindValue(3,$filtro);
    $query->bindValue(4,$valor);
    $query->bindValue(5,$valor2);
    $query->bindValue(6,$orden);
    $query->bindValue(7,$tipo);
    $query->bindValue(8,(int)$codusu,PDO::PARAM_INT);
    $query->bindValue(9,$fijado ? 1 : 0,PDO::PARAM_INT);
   $query->execute();

    
    /* La tabla de resultados es de un solo uso. El "drop table" que estaba
       escrito abajo NUNCA se ejecuto: estaba despues del return. Ahora el
       borrado lo hace el propio procedimiento, que arranca con un
       IF OBJECT_ID(...) IS NOT NULL DROP TABLE antes de crearla.

       Tambien se saco un echo "No se encontraron resultados en la consulta."
       que habia aca: esta respuesta es JSON, y ese texto suelto adelante la
       dejaba invalida. Un filtro con cero resultados -que es una respuesta
       perfectamente normal- terminaba mostrandose como un error de carga.
       Cero filas se devuelve como cero filas. */
    $sql = "select * from ##TablaTemporalFiltros2";
    $query = $conectar->prepare($sql);
    $query->execute();
    return $query->fetchAll(PDO::FETCH_ASSOC);
}

   public function borrar($tabla1,$nombrecampos1,$codusu=0){
    $conectar = parent::Conexion();

    $sql = "exec borrar_todo1 ?,?,?";
    $query = $conectar->prepare($sql);

    $query->bindValue(1,$tabla1);
    $query->bindValue(2,$nombrecampos1);
    $query->bindValue(3,(int)$codusu,PDO::PARAM_INT);
   $query->execute();
    
    
    /* La tabla de resultados es de un solo uso. El "drop table" que estaba
       escrito abajo NUNCA se ejecuto: estaba despues del return. Ahora el
       borrado lo hace el propio procedimiento, que arranca con un
       IF OBJECT_ID(...) IS NOT NULL DROP TABLE antes de crearla.

       Tambien se saco un echo "No se encontraron resultados en la consulta."
       que habia aca: esta respuesta es JSON, y ese texto suelto adelante la
       dejaba invalida. Un filtro con cero resultados -que es una respuesta
       perfectamente normal- terminaba mostrandose como un error de carga.
       Cero filas se devuelve como cero filas. */
    $sql = "select * from ##TablaTemporalFiltros2";
    $query = $conectar->prepare($sql);
    $query->execute();
    return $query->fetchAll(PDO::FETCH_ASSOC);
}



public function mostrar_filtro($codigotabla,$nombrecampo,$codusu){
      $conectar = parent::Conexion();

      /* Todo el SQL que estaba escrito aca se fue al procedimiento
         dbo.mostrar_filtro_usuario. Dos motivos:

         1) La consulta buscaba el campo por nomcampver SIN decir de que
            tabla. "USUARIO" y "ESTADO" existen como nombre visible en mas de
            una pantalla, asi que la subconsulta devolvia mas de una fila y
            reventaba con "La subconsulta ha devuelto mas de un valor". De
            las 7 columnas de Compras, 2 fallaban.
         2) Ahora tambien hace falta devolver "fijado", para que el modal
            sepa si tildar la casilla al abrirse.

         Devuelve SIEMPRE una fila: si la columna no tiene filtro guardado,
         viene con los campos vacios. Asi el JS no tiene que distinguir entre
         "no hay filtro" y "fallo la consulta". */
    $sql = "exec mostrar_filtro_usuario ?,?,?";
    $query = $conectar->prepare($sql);
    $query->bindValue(1,$codigotabla);
    $query->bindValue(2,$nombrecampo);
    $query->bindValue(3,(int)$codusu,PDO::PARAM_INT);
    $query->execute();
    return $query->fetchAll(PDO::FETCH_ASSOC);
}

      public function modulos($tablas){
      $conectar = parent::Conexion();    
    $sql = "DECLARE @tableName NVARCHAR(255) = ?;
WITH Numeradas AS (
    SELECT 
	dbo.campos.codcamp,
        dbo.campos.nomcampver,
	dbo.campos.estado,
        dbo.tabla.nomtab,
        ROW_NUMBER() OVER (ORDER BY dbo.tabla.codtab) AS Posicion
    FROM dbo.campos INNER JOIN
dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
WHERE  (dbo.tabla.nomtab = @tableName  AND campos.nomcamp1 NOT IN (
    SELECT COLUMN_NAME
    FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE
    WHERE TABLE_NAME = @tableName
    AND OBJECTPROPERTY(OBJECT_ID(CONSTRAINT_NAME), 'IsPrimaryKey') = 1
)) and dbo.campos.visible='SI'
)
SELECT 
    codcamp,nomcampver,estado,Posicion as posicion,nomtab
FROM Numeradas";
    $query = $conectar->prepare($sql);
    $query->bindValue(1,$tablas);
   $query->execute();
    return $query->fetchAll(PDO::FETCH_ASSOC);
}


   /* =====================================================================
      MOSTRAR U OCULTAR UNA COLUMNA DE LA GRILLA

      Los dos metodos terminaban con

          return $query->fetchAll(PDO::FETCH_ASSOC);

      sobre un UPDATE. Un UPDATE no devuelve filas, asi que fetchAll() tira

          SQLSTATE[IMSSP]: The active result for the query contains no fields.

      y eso es un FATAL de PHP, no un error manejado. Lo llamativo es que el
      UPDATE ya se habia ejecutado: el campo SI se activaba o desactivaba en la
      base, pero la respuesta que le llegaba al navegador era un fatal en vez
      de nada, la pantalla no se enteraba, y el cambio no se veia hasta
      recargar a mano. En el error.log de Apache estan todos los intentos:

          Uncaught PDOException ... Funciones1->update_campos_habilitar('2027')
          Uncaught PDOException ... Funciones1->update_campos_deshabilitar('3122')

      Ahora devuelven cuantas filas tocaron, que es lo unico que hay para
      devolver de un UPDATE, y sirve para saber si el codcamp existia.

      ERRMODE_EXCEPTION para que un fallo real -un codcamp que no existe, la
      base caida- llegue como excepcion al controlador en vez de tragarse. */
   public function update_campos_habilitar($codcamp){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $sql="update campos set estado='SI' where codcamp=?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codcamp,PDO::PARAM_INT);
            $query->execute();
            return $query->rowCount();
        }

        public function update_campos_deshabilitar($codcamp){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $sql="update campos set estado='NO' where codcamp=?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codcamp,PDO::PARAM_INT);
            $query->execute();
            return $query->rowCount();
        }
        
public function get_todo($tabla){
            $conectar=parent::Conexion();
            $sql="exec listar ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$tabla);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
           
        }
        
        public function get_campos($tableName){
    $conectar = parent::Conexion();
    $sql = "DECLARE @tableName NVARCHAR(255) = :tableName;
            SELECT dbo.campos.nomcampver
            FROM dbo.campos INNER JOIN
            dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
            WHERE (dbo.tabla.nomtab = @tableName AND dbo.campos.estado = 'SI')";
    $query = $conectar->prepare($sql);
    $query->bindValue(':tableName', $tableName, PDO::PARAM_STR);
    $query->execute();
    return $query->fetchAll(PDO::FETCH_ASSOC);
}

   /* =====================================================================
      EL MAPA DE PERMISOS DE UN ROL

      ANTES hacia INNER JOIN con PermisosRoles, asi que devolvia SOLO las
      pantallas que ya tenian fila para ese rol. Consecuencia: a un rol
      nuevo no se le podia dar ni un permiso -la pantalla salia vacia- y al
      rol "Jefe de Area", que tenia una sola fila, se le veia un solo
      submodulo. Habia que entrar a la base a mano para crear las filas.

      AHORA lista TODOS los submodulos que tienen url_menu, cruzados con
      los cuatro permisos, y trae el estado del rol con LEFT JOIN: donde no
      hay fila, el estado es 'NO' y el codperrol viene NULL. La fila se crea
      en el primer clic -eso lo hace set_permiso_rol()-, igual que en la
      pantalla de permisos por usuario.

      Quedan afuera los submodulos sin url_menu ("Eliminar Usuario", "Crear
      Producto"): el control de permisos pregunta justamente por url_menu,
      asi que un permiso sobre ellos no significaria nada.

      Se devuelve codsubmod y el codper de cada accion: son los que necesita
      el boton para crear la fila cuando todavia no existe. Codperrol_* se
      sigue devolviendo para no cambiarle la forma a nadie que la lea.
      ===================================================================== */
   public function modulos_sub($rol){
      $conectar = parent::Conexion();
    $sql = "SELECT
    M.nommod AS Modulo,
    S.nomsubmod AS Submodulo,
    S.codsubmod AS Codsubmod,
    MAX(CASE WHEN P.nomper = 'Ver'        THEN ISNULL(PR.estado, 'NO') ELSE NULL END) AS Ver,
    MAX(CASE WHEN P.nomper = 'Guardar'    THEN ISNULL(PR.estado, 'NO') ELSE NULL END) AS Guardar,
    MAX(CASE WHEN P.nomper = 'Actualizar' THEN ISNULL(PR.estado, 'NO') ELSE NULL END) AS Actualizar,
    MAX(CASE WHEN P.nomper = 'Eliminar'   THEN ISNULL(PR.estado, 'NO') ELSE NULL END) AS Eliminar,
    MAX(CASE WHEN P.nomper = 'Ver'        THEN PR.codperrol ELSE NULL END) AS Codperrol_Ver,
    MAX(CASE WHEN P.nomper = 'Guardar'    THEN PR.codperrol ELSE NULL END) AS Codperrol_Guardar,
    MAX(CASE WHEN P.nomper = 'Actualizar' THEN PR.codperrol ELSE NULL END) AS Codperrol_Actualizar,
    MAX(CASE WHEN P.nomper = 'Eliminar'   THEN PR.codperrol ELSE NULL END) AS Codperrol_Eliminar,
    MAX(CASE WHEN P.nomper = 'Ver'        THEN P.codper ELSE NULL END) AS Codper_Ver,
    MAX(CASE WHEN P.nomper = 'Guardar'    THEN P.codper ELSE NULL END) AS Codper_Guardar,
    MAX(CASE WHEN P.nomper = 'Actualizar' THEN P.codper ELSE NULL END) AS Codper_Actualizar,
    MAX(CASE WHEN P.nomper = 'Eliminar'   THEN P.codper ELSE NULL END) AS Codper_Eliminar
FROM
    dbo.Submodulos S
INNER JOIN
    dbo.Modulos M ON S.codmod = M.codmod
CROSS JOIN
    dbo.Permisos P
LEFT JOIN
    dbo.PermisosRoles PR ON PR.codsubmod = S.codsubmod
                        AND PR.codper    = P.codper
                        AND PR.codrol    = ?
WHERE
    S.url_menu IS NOT NULL
    AND LTRIM(RTRIM(S.url_menu)) <> ''
    AND P.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
GROUP BY
    M.nommod,
    S.nomsubmod,
    S.codsubmod
ORDER BY
    M.nommod,
    S.nomsubmod;";
    $query = $conectar->prepare($sql);
    $query->bindValue(1,$rol);
    $query->execute();
    return $query->fetchAll(PDO::FETCH_ASSOC);
}

   /* Pone un permiso de un rol en 'SI' o en 'NO', creando la fila si no
      existe. Es lo que permite empezar a darle permisos a un rol nuevo.

      El UPDATE primero y el INSERT solo si no toco nada: con el unico de
      (codrol, codsubmod, codper) no pueden quedar dos filas contradictorias
      -una que la pantalla muestra y otra que el control aplica-. */
   public function set_permiso_rol($codrol, $codsubmod, $codper, $estado){
      $conectar = parent::Conexion();

      $up = $conectar->prepare(
          "UPDATE dbo.PermisosRoles SET estado = ?
           WHERE codrol = ? AND codsubmod = ? AND codper = ?");
      $up->bindValue(1,$estado,PDO::PARAM_STR);
      $up->bindValue(2,(int)$codrol,PDO::PARAM_INT);
      $up->bindValue(3,(int)$codsubmod,PDO::PARAM_INT);
      $up->bindValue(4,(int)$codper,PDO::PARAM_INT);
      $up->execute();

      if ($up->rowCount() > 0) { return true; }

      $ins = $conectar->prepare(
          "INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
           SELECT ?, ?, ?, ?
           WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles
                             WHERE codrol = ? AND codsubmod = ? AND codper = ?)");
      $ins->bindValue(1,(int)$codrol,PDO::PARAM_INT);
      $ins->bindValue(2,(int)$codsubmod,PDO::PARAM_INT);
      $ins->bindValue(3,(int)$codper,PDO::PARAM_INT);
      $ins->bindValue(4,$estado,PDO::PARAM_STR);
      $ins->bindValue(5,(int)$codrol,PDO::PARAM_INT);
      $ins->bindValue(6,(int)$codsubmod,PDO::PARAM_INT);
      $ins->bindValue(7,(int)$codper,PDO::PARAM_INT);
      $ins->execute();
      return true;
   }

  public function update_subcampos_habilitar($codperrol){
            $conectar=parent::Conexion();
            $sql="update PermisosRoles set estado='SI' where codperrol=?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codperrol);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }

        /* TODO: Deshabilitar permiso al rol */
        public function update_subcampos_deshabilitar($codperrol){
            $conectar=parent::Conexion();
            $sql="update PermisosRoles set estado='NO' where codperrol=?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codperrol);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }




}






?>
