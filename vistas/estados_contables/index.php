<?php
/* Puerta de entrada de los ESTADOS CONTABLES.
   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML. */
require_once("../../conexion/conexion.php");
if (!isset($_SESSION["codusu"])) { header("Location: ../../index.php"); exit; }
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">
<head>
<title>Veterinaria | Estados Contables</title>
<?php require_once("../html/head.php"); ?>
<style>
  /* Los importes solo se comparan de un vistazo alineados a la derecha y con
     ancho fijo: con fuente proporcional el '1' es mas angosto que el '8'. */
  .ec-imp { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
            text-align: right; white-space: nowrap; font-size: .85rem; }
  #ec_bal td, #ec_bal th, #ec_res td, #ec_res th { padding: .25rem .5rem; }
  #ec_bal .n1 > td, #ec_res .n1 > td { background:#e9edf2; font-weight:600; }
  #ec_bal .n2 > td, #ec_res .n2 > td { background:#f2f5f8; font-weight:600; }
  #ec_bal .n3 > td, #ec_res .n3 > td { background:#f8fafb; }
  .ec-cod { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size:.8rem; }
  .ec-ok  { color:#0a7d3f; font-weight:600; }
  .ec-mal { color:#c0392b; font-weight:600; }
  .ec-tarjeta .valor { font-size:1.3rem; font-weight:600; line-height:1.1; }
  /* La linea del resultado dentro del patrimonio no sale de ninguna cuenta:
     se calcula. Que se vea distinta evita que alguien la busque en el plan. */
  #ec_bal tr.calc > td { background:#fff6e5; font-style:italic; }
</style>
</head>
<body>
    <div id="layout-wrapper">
<?php require_once("../html/header.php"); ?>
<?php require_once("../html/menu.php"); ?>
        <div class="main-content">
            <div class="page-content">
                <div class="container-fluid">

                    <div class="row"><div class="col-12">
                        <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                            <h4 class="mb-sm-0">ESTADOS CONTABLES</h4>
                            <div class="page-title-right"><ol class="breadcrumb m-0">
                                <li class="breadcrumb-item"><a href="javascript: void(0);">Contabilidad</a></li>
                                <li class="breadcrumb-item active">ESTADOS CONTABLES</li>
                            </ol></div>
                        </div>
                    </div></div>

                    <div id="ec_aviso" class="alert d-none" role="alert"></div>

                    <div class="card"><div class="card-body py-2">
                        <div class="row gy-2 align-items-end">
                            <div class="col-12 col-md-4">
                                <label class="form-label small mb-1" for="ec_ejercicio">Ejercicio</label>
                                <select class="form-select form-select-sm" id="ec_ejercicio">
                                    <option value="">— fechas a mano —</option>
                                </select>
                            </div>
                            <div class="col-6 col-md-2">
                                <label class="form-label small mb-1" for="ec_desde">Desde</label>
                                <input type="date" class="form-control form-control-sm" id="ec_desde">
                            </div>
                            <div class="col-6 col-md-2">
                                <label class="form-label small mb-1" for="ec_hasta">Hasta</label>
                                <input type="date" class="form-control form-control-sm" id="ec_hasta">
                            </div>
                            <div class="col-12 col-md-4 text-md-end">
                                <span class="small text-muted">El Estado de Resultados toma el período completo.<br>
                                El Balance General es una foto al <b id="ec_foto">—</b>.</span>
                            </div>
                        </div>
                    </div></div>

                    <!-- EL VEREDICTO: es lo primero que hay que ver -->
                    <div class="card ec-tarjeta"><div class="card-body">
                        <div class="row text-center gy-3">
                            <div class="col-6 col-md-3">
                                <div class="valor ec-imp" id="ec_activo">—</div>
                                <div class="small text-muted">activo</div>
                            </div>
                            <div class="col-6 col-md-3">
                                <div class="valor ec-imp" id="ec_pas_pat">—</div>
                                <div class="small text-muted">pasivo + patrimonio</div>
                            </div>
                            <div class="col-6 col-md-3">
                                <div class="valor ec-imp" id="ec_result">—</div>
                                <div class="small text-muted">resultado del ejercicio</div>
                            </div>
                            <div class="col-6 col-md-3">
                                <div class="valor" id="ec_cuadra">—</div>
                                <div class="small text-muted">¿cuadra?</div>
                            </div>
                        </div>
                        <div class="alert mt-3 mb-0 d-none" id="ec_veredicto" role="alert"></div>
                    </div></div>

                    <ul class="nav nav-tabs nav-tabs-custom mb-3" role="tablist">
                        <li class="nav-item"><a class="nav-link active" data-bs-toggle="tab"
                            href="#tab_bal" role="tab">Balance General</a></li>
                        <li class="nav-item"><a class="nav-link" data-bs-toggle="tab"
                            href="#tab_res" role="tab">Estado de Resultados</a></li>
                    </ul>

                    <div class="tab-content">

                        <!-- ============ BALANCE GENERAL ============ -->
                        <div class="tab-pane active" id="tab_bal" role="tabpanel">
                            <div class="card">
                                <div class="card-header d-flex flex-wrap align-items-center gap-3">
                                    <h5 class="card-title mb-0 me-auto">Estado de Situación Patrimonial</h5>
                                    <div class="form-check form-switch mb-0">
                                        <input class="form-check-input" type="checkbox" id="ec_bal_imp">
                                        <label class="form-check-label small" for="ec_bal_imp">Sólo cuentas imputables</label>
                                    </div>
                                    <button type="button" class="btn btn-light btn-sm" id="ec_bal_csv">Bajar CSV</button>
                                </div>
                                <div class="card-body pt-2">
                                    <div class="table-responsive">
                                        <table class="table table-sm mb-0" id="ec_bal">
                                            <thead><tr>
                                                <th style="width:120px">Código</th>
                                                <th>Cuenta</th>
                                                <th class="text-end" style="width:170px">Importe</th>
                                            </tr></thead>
                                            <tbody id="ec_bal_cuerpo">
                                                <tr><td colspan="3" class="text-muted">Cargando…</td></tr>
                                            </tbody>
                                        </table>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <!-- ============ ESTADO DE RESULTADOS ============ -->
                        <div class="tab-pane" id="tab_res" role="tabpanel">
                            <div class="card">
                                <div class="card-header d-flex flex-wrap align-items-center gap-3">
                                    <h5 class="card-title mb-0 me-auto">Estado de Resultados</h5>
                                    <div class="form-check form-switch mb-0">
                                        <input class="form-check-input" type="checkbox" id="ec_res_imp">
                                        <label class="form-check-label small" for="ec_res_imp">Sólo cuentas imputables</label>
                                    </div>
                                    <button type="button" class="btn btn-light btn-sm" id="ec_res_csv">Bajar CSV</button>
                                </div>
                                <div class="card-body pt-2">
                                    <div class="table-responsive">
                                        <table class="table table-sm mb-0" id="ec_res">
                                            <thead><tr>
                                                <th style="width:120px">Código</th>
                                                <th>Cuenta</th>
                                                <th class="text-end" style="width:170px">Importe</th>
                                            </tr></thead>
                                            <tbody id="ec_res_cuerpo">
                                                <tr><td colspan="3" class="text-muted">Cargando…</td></tr>
                                            </tbody>
                                        </table>
                                    </div>
                                </div>
                            </div>
                        </div>

                    </div>
                </div>
            </div>
<?php require_once("../html/footer.php"); ?>
    </div>
    <?php require_once("../html/js.php"); ?>
    <script src="funciones_estados.js?v=<?php echo @filemtime(__DIR__ . '/funciones_estados.js'); ?>"></script>

<!-- AVISO DE SESION VENCIDA. Sin esto, con la sesion caida los controladores
     contestan 401 y la pantalla se queda cargando sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>
