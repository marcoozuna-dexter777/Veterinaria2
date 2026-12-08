<?php
/* =========================================================================
   PLANTILLA de credenciales. Este archivo SI se puede compartir y versionar:
   no tiene la contrasena de verdad.

   Para que el sistema funcione hay que copiarlo como:

       conexion/credenciales.php

   y poner ahi la contrasena real. Ese otro archivo NO se comparte ni se
   sube a ningun repositorio.

   Por que separarlo del codigo:
   La contrasena estaba escrita dentro de conexion.php, que es codigo fuente:
   viaja en cada copia del proyecto, en cada backup y en cada commit si algun
   dia esto va a git. Un secreto en un archivo de codigo se filtra por
   descuido, no por ataque. Aca queda en un solo archivo, con un solo
   proposito, facil de excluir y facil de rotar.

   Si mas adelante suben esto a git, agregar al .gitignore:

       conexion/credenciales.php
   ========================================================================= */

return array(

    'servidor' => 'localhost',
    'base'     => 'Veterinaria',

    /* Usuario creado con conexion/crear_usuario_bd.sql.
       No es 'sa': solo puede leer y escribir datos de la base Veterinaria y
       ejecutar sus procedimientos. No puede borrar tablas, crear cuentas,
       ver otras bases ni ejecutar comandos de Windows. */
    'usuario'  => 'veterinaria_app',

    /* La contrasena que pusiste en el script. */
    'password' => 'CAMBIAR_ESTA_CONTRASENA_2026',

);
