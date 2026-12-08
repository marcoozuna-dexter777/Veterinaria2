<?php
/* Puerta de entrada de MOTIVOS DE AJUSTE.

   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML. */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");
    exit;
}

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">

<head>
<title>Veterinaria | Motivos de Ajuste</title>
<?php require_once("../html/head.php"); ?>
<style>
  #mot_wrap { max-width: 980px; }
  #mot_wrap table { font-size: .9rem; }
  #mot_wrap .mot-baja td { opacity: .55; }
  #mot_wrap .mot-usos { font-size: .78rem; color: #6c757d; }
  #mot_wrap .mot-desc { color: #6c757d; font-size: .82rem; }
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
                                <h4 class="mb-sm-0">MOTIVOS DE AJUSTE</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">MOTIVOS DE AJUSTE</li>
                                    </ol>
                                </div>

                            </div>
                        </div>
                    </div>
                    <!-- end page title -->

                    <input type="hidden" id="mot_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <div class="row">
                        <div class="col-12" id="mot_wrap">

                            <div id="mot_aviso" class="alert d-none" role="alert"></div>

                            <div class="card">
                                <div class="card-header">
                                    <h5 class="card-title mb-1" id="mot_titulo_form">Nuevo motivo</h5>
                                    <p class="text-muted mb-0 small">
                                        El motivo explica por qué se ajustó el stock. Es lo que después
                                        permite saber cuánto se perdió por vencimiento o por rotura.
                                    </p>
                                </div>
                                <div class="card-body">
                                    <input type="hidden" id="mot_codigo" value=""/>
                                    <div class="row gy-3">
                                        <div class="col-md-5">
                                            <label class="form-label" for="mot_nombre">Nombre</label>
                                            <input type="text" class="form-control" id="mot_nombre"
                                                   maxlength="50" placeholder="VENCIMIENTO, ROTURA…">
                                            <div class="form-text">No se puede repetir. Hasta 50 caracteres.</div>
                                        </div>
                                        <div class="col-md-3">
                                            <label class="form-label" for="mot_tipo">Tipo</label>
                                            <select class="form-select" id="mot_tipo">
                                                <option value="SALIDA">SALIDA — saca mercadería</option>
                                                <option value="ENTRADA">ENTRADA — la suma</option>
                                                <option value="AMBOS">AMBOS — sirve para las dos</option>
                                            </select>
                                            <div class="form-text">Para qué lado del ajuste se ofrece.</div>
                                        </div>
                                        <div class="col-md-4">
                                            <label class="form-label" for="mot_desc">Descripción</label>
                                            <input type="text" class="form-control" id="mot_desc"
                                                   maxlength="255" placeholder="Opcional">
                                        </div>
                                    </div>
                                </div>
                                <div class="card-footer d-flex align-items-center gap-2">
                                    <button type="button" class="btn btn-primary btn-sm" id="mot_guardar">Guardar</button>
                                    <button type="button" class="btn btn-light btn-sm d-none" id="mot_cancelar">Cancelar</button>
                                    <span class="small text-muted" id="mot_estado"></span>
                                </div>
                            </div>

                            <div class="card">
                                <div class="card-header">
                                    <h5 class="card-title mb-0">Los motivos cargados</h5>
                                </div>
                                <div class="card-body">
                                    <div class="table-responsive">
                                        <table class="table table-sm align-middle mb-0">
                                            <thead>
                                                <tr>
                                                    <th>Nombre</th>
                                                    <th>Tipo</th>
                                                    <th>Descripción</th>
                                                    <th>Estado</th>
                                                    <th></th>
                                                </tr>
                                            </thead>
                                            <tbody id="mot_cuerpo">
                                                <tr><td colspan="5" class="text-muted">Cargando…</td></tr>
                                            </tbody>
                                        </table>
                                    </div>
                                </div>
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
    $v_func  = @filemtime(__DIR__ . "/funciones_motivos.js");
    $v_boton = @filemtime(__DIR__ . "/../html/boton.js");
    ?>
    <script src="funciones_motivos.js?v=<?php echo $v_func; ?>"></script>
    <script src="../html/boton.js?v=<?php echo $v_boton; ?>"></script>


<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>
