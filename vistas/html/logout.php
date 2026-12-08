<?php
    require_once("../../conexion/conexion.php");
    header("Location:".Conectar::ruta());
    session_destroy();
    exit();
?>