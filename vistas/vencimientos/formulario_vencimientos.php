<?php
/* Fragmento: lo incluye vistas/vencimientos/index.php.

   Esta pantalla SOLO LEE: no tiene formulario ni modal. El archivo existe
   porque el esqueleto de todos los modulos lo incluye, y tenerlo vacio es
   mas claro que sacar la linea del include y que el dia de manana alguien
   no entienda por que este modulo es distinto.

   Dar de baja lo vencido se hace desde Inventarios, con un ajuste. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
?>
