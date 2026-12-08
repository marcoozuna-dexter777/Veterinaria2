<?php
/* Puerta de entrada del PLAN DE CUENTAS.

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
<title>Veterinaria | Plan de Cuentas</title>
<?php require_once("../html/head.php"); ?>
<style>
  /* El arbol se lee por la sangria, asi que la fuente tiene que ser de ancho
     fijo en la columna del codigo: con fuente proporcional '1.1.01.001' y
     '1.2.02.005' no arrancan en la misma columna y el arbol se ve torcido. */
  #pc_tabla .pc-cod { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
                      font-size: .85rem; white-space: nowrap; }
  #pc_tabla td { padding-top: .25rem; padding-bottom: .25rem; }
  #pc_tabla .pc-n1 > td { background: #f1f3f6; font-weight: 600; }
  #pc_tabla .pc-n2 > td { background: #f8f9fa; font-weight: 600; }
  #pc_tabla .pc-n3 > td { font-weight: 500; }
  #pc_tabla .pc-baja td { opacity: .45; }
  #pc_tabla .pc-baja .pc-nom { text-decoration: line-through; }
  /* text-decoration se hereda y un hijo no la puede cancelar; solo se
     escapa con display:inline-block. Hace falta para los badges. */
  #pc_tabla .pc-baja .badge { display: inline-block; text-decoration: none; }
  #pc_tabla .pc-acc { white-space: nowrap; }
  .pc-sangria { display: inline-block; }
  #pc_resumen .card-body { padding: .6rem .9rem; }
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
                                <h4 class="mb-sm-0">PLAN DE CUENTAS</h4>
                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Contabilidad</a></li>
                                        <li class="breadcrumb-item active">PLAN DE CUENTAS</li>
                                    </ol>
                                </div>
                            </div>
                        </div>
                    </div>
                    <!-- end page title -->

                    <input type="hidden" id="pc_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <div id="pc_aviso" class="alert d-none" role="alert"></div>

                    <div class="row">

                        <!-- ============ EL ARBOL ============ -->
                        <div class="col-lg-8">
                            <div class="card">
                                <div class="card-header d-flex flex-wrap align-items-center gap-2">
                                    <h5 class="card-title mb-0 me-auto">El árbol de cuentas</h5>

                                    <input type="search" class="form-control form-control-sm" id="pc_buscar"
                                           style="max-width:220px" placeholder="Buscar código o nombre…">

                                    <div class="form-check form-switch mb-0">
                                        <input class="form-check-input" type="checkbox" id="pc_ver_bajas">
                                        <label class="form-check-label small" for="pc_ver_bajas">Ver las dadas de baja</label>
                                    </div>

                                    <button type="button" class="btn btn-light btn-sm" id="pc_colapsar">Contraer todo</button>
                                </div>

                                <div class="card-body pt-2">
                                    <div class="table-responsive">
                                        <table class="table table-sm align-middle mb-0" id="pc_tabla">
                                            <thead>
                                                <tr>
                                                    <th style="width:30%">Código</th>
                                                    <th>Nombre</th>
                                                    <th style="width:90px">Imputa</th>
                                                    <th style="width:70px">D/A</th>
                                                    <th style="width:110px"></th>
                                                </tr>
                                            </thead>
                                            <tbody id="pc_cuerpo">
                                                <tr><td colspan="5" class="text-muted">Cargando…</td></tr>
                                            </tbody>
                                        </table>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <!-- ============ EL FORMULARIO ============ -->
                        <div class="col-lg-4">

                            <div class="card" id="pc_resumen">
                                <div class="card-body">
                                    <div class="small text-muted" id="pc_conteo">—</div>
                                </div>
                            </div>

                            <div class="card">
                                <div class="card-header">
                                    <h5 class="card-title mb-1" id="pc_titulo_form">Nueva cuenta</h5>
                                    <p class="text-muted mb-0 small">
                                        Sólo las cuentas <strong>imputables</strong> reciben asientos.
                                        Una cuenta con subcuentas deja de serlo automáticamente.
                                    </p>
                                </div>

                                <div class="card-body">
                                    <input type="hidden" id="pc_codigo_cuenta" value=""/>

                                    <div class="mb-3">
                                        <label class="form-label" for="pc_padre">Cuelga de</label>
                                        <select class="form-select form-select-sm" id="pc_padre"></select>
                                        <div class="form-text">Al elegirla se propone el código que sigue.</div>
                                    </div>

                                    <div class="mb-3">
                                        <label class="form-label" for="pc_codigo">Código</label>
                                        <input type="text" class="form-control form-control-sm" id="pc_codigo"
                                               maxlength="20" placeholder="1.1.01.006">
                                        <div class="form-text">Tiene que empezar con el código de la cuenta de la que cuelga.</div>
                                    </div>

                                    <div class="mb-3">
                                        <label class="form-label" for="pc_nombre">Nombre</label>
                                        <input type="text" class="form-control form-control-sm" id="pc_nombre"
                                               maxlength="120" placeholder="Caja Chica Sucursal">
                                    </div>

                                    <div class="row gy-3">
                                        <div class="col-6">
                                            <label class="form-label" for="pc_imputable">Imputable</label>
                                            <select class="form-select form-select-sm" id="pc_imputable">
                                                <option value="SI">SÍ — recibe asientos</option>
                                                <option value="NO">NO — sólo agrupa</option>
                                            </select>
                                        </div>
                                        <div class="col-6">
                                            <label class="form-label" for="pc_naturaleza">Naturaleza</label>
                                            <select class="form-select form-select-sm" id="pc_naturaleza">
                                                <option value="D">Deudora</option>
                                                <option value="A">Acreedora</option>
                                            </select>
                                        </div>
                                    </div>

                                    <div class="mt-3">
                                        <label class="form-label" for="pc_desc">Descripción</label>
                                        <input type="text" class="form-control form-control-sm" id="pc_desc"
                                               maxlength="255" placeholder="Opcional">
                                    </div>
                                </div>

                                <div class="card-footer d-flex align-items-center gap-2">
                                    <button type="button" class="btn btn-primary btn-sm" id="pc_guardar">Guardar</button>
                                    <button type="button" class="btn btn-light btn-sm d-none" id="pc_cancelar">Cancelar</button>
                                    <span class="small text-muted" id="pc_estado"></span>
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
    <script src="funciones_plan_cuentas.js?v=<?php echo @filemtime(__DIR__ . '/funciones_plan_cuentas.js'); ?>"></script>

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la pantalla se queda cargando para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>
