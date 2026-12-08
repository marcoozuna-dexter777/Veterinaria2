<?php
/* Puerta de entrada de CONFIGURACION DEL SISTEMA.

   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML. Tampoco puede haber una linea
   en blanco arriba del <?php, que ya cuenta como salida. */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");   // el login vive en la raiz
    exit;
}

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">

<head>
<title>Veterinaria | Configuración</title>
<?php require_once("../html/head.php"); ?>
<style>
  /* Una sola columna angosta: son campos para leer y completar, no una
     grilla para comparar. Ancho de lectura, no de pantalla. */
  #cfg_wrap { max-width: 920px; }
  #cfg_wrap .form-label { margin-bottom: .15rem; font-weight: 500; }
  #cfg_wrap .form-text { margin-top: .1rem; }
  #cfg_wrap .card { margin-bottom: 1rem; }
  #cfg_wrap .cfg-clave {
      font-family: ui-monospace, Consolas, monospace;
      font-size: .72rem; color: #6c757d;
  }
  #cfg_wrap .cfg-sin-cargar { border-color: #dc3545; }
  #cfg_wrap .cfg-grupo-pie { display:flex; align-items:center; gap:.75rem; }
  #cfg_wrap .cfg-estado { font-size:.82rem; }
</style>
</head>

<body>

    <div id="layout-wrapper">

<?php require_once("../html/header.php"); ?>

<?php require_once("../html/menu.php"); ?>

        <div class="main-content">

            <div class="page-content">
                <div class="container-fluid">

                    <!-- start page title -->
                    <div class="row">
                        <div class="col-12">
                            <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                                <h4 class="mb-sm-0">CONFIGURACIÓN</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">CONFIGURACIÓN</li>
                                    </ol>
                                </div>

                            </div>
                        </div>
                    </div>
                    <!-- end page title -->

                    <input type="hidden" id="cfg_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <div class="row">
                        <div class="col-12" id="cfg_wrap">

                            <div id="cfg_aviso" class="alert alert-danger d-none" role="alert"></div>

                            <!-- Acá los arma funciones_configuracion.js, agrupadas. -->
                            <div id="cfg_grupos">
                                <div class="text-muted">Cargando la configuración…</div>
                            </div>

                        </div>
                    </div>

                </div>
                <!-- container-fluid -->
            </div>
            <!-- End Page-content -->

<?php require_once("../html/footer.php"); ?>
    </div>
    <?php require_once("../html/js.php"); ?>
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
    <script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>
    <?php
    /* La fecha del archivo pegada a la URL: filemtime cambia sola al
       guardar, así que el navegador pide el .js de nuevo cuando cambió y
       sigue usando el que tiene cuando no. */
    $v_func = @filemtime(__DIR__ . "/funciones_configuracion.js");
    $v_boton = @filemtime(__DIR__ . "/../html/boton.js");
    ?>
    <script src="funciones_configuracion.js?v=<?php echo $v_func; ?>"></script>
    <script src="../html/boton.js?v=<?php echo $v_boton; ?>"></script>


<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>
