<?php
/* Puerta de entrada del MAYOR Y BALANCE.
   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML. */
require_once("../../conexion/conexion.php");
if (!isset($_SESSION["codusu"])) { header("Location: ../../index.php"); exit; }
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">
<head>
<title>Veterinaria | Mayor y Balance</title>
<?php require_once("../html/head.php"); ?>
<style>
  /* Los importes solo se comparan de un vistazo alineados a la derecha y con
     ancho fijo: con fuente proporcional el '1' es mas angosto que el '8'. */
  .mb-imp { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
            text-align: right; white-space: nowrap; font-size: .85rem; }
  #mb_bal td, #mb_bal th, #mb_may td, #mb_may th { padding: .25rem .5rem; }
  #mb_bal .n1 > td { background:#e9edf2; font-weight:600; }
  #mb_bal .n2 > td { background:#f2f5f8; font-weight:600; }
  #mb_bal .n3 > td { background:#f8fafb; }
  #mb_bal .agrupa { color:#5a6b7c; }
  #mb_may tr.anul td { opacity:.5; }
  .mb-cod { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size:.8rem; }
  .mb-ok  { color:#0a7d3f; font-weight:600; }
  .mb-mal { color:#c0392b; font-weight:600; }
  .mb-tarjeta .valor { font-size:1.3rem; font-weight:600; line-height:1.1; }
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
                            <h4 class="mb-sm-0">MAYOR Y BALANCE</h4>
                            <div class="page-title-right"><ol class="breadcrumb m-0">
                                <li class="breadcrumb-item"><a href="javascript: void(0);">Contabilidad</a></li>
                                <li class="breadcrumb-item active">MAYOR Y BALANCE</li>
                            </ol></div>
                        </div>
                    </div></div>

                    <div id="mb_aviso" class="alert d-none" role="alert"></div>

                    <div class="card"><div class="card-body py-2">
                        <div class="row gy-2 align-items-end">
                            <div class="col-6 col-md-2">
                                <label class="form-label small mb-1" for="mb_desde">Desde</label>
                                <input type="date" class="form-control form-control-sm" id="mb_desde">
                            </div>
                            <div class="col-6 col-md-2">
                                <label class="form-label small mb-1" for="mb_hasta">Hasta</label>
                                <input type="date" class="form-control form-control-sm" id="mb_hasta">
                            </div>
                            <div class="col-12 col-md-8 text-md-end">
                                <span class="small text-muted">Sin fechas se toma todo lo que hay.</span>
                            </div>
                        </div>
                    </div></div>

                    <!-- EL VEREDICTO: es lo primero que hay que ver -->
                    <div class="card mb-tarjeta"><div class="card-body">
                        <div class="row text-center gy-3">
                            <div class="col-6 col-md-3">
                                <div class="valor mb-imp" id="mb_debe">—</div>
                                <div class="small text-muted">suma del debe</div>
                            </div>
                            <div class="col-6 col-md-3">
                                <div class="valor mb-imp" id="mb_haber">—</div>
                                <div class="small text-muted">suma del haber</div>
                            </div>
                            <div class="col-6 col-md-3">
                                <div class="valor mb-imp" id="mb_resultado">—</div>
                                <div class="small text-muted">resultado del período<br>
                                    <span style="font-size:.75rem" id="mb_res_detalle">—</span></div>
                            </div>
                            <div class="col-6 col-md-3">
                                <div class="valor" id="mb_cuadra">—</div>
                                <div class="small text-muted">¿cuadra?</div>
                            </div>
                        </div>
                        <div class="alert mt-3 mb-0 d-none" id="mb_veredicto" role="alert"></div>
                    </div></div>

                    <ul class="nav nav-tabs nav-tabs-custom mb-3" role="tablist">
                        <li class="nav-item"><a class="nav-link active" data-bs-toggle="tab"
                            href="#tab_balance" role="tab">Balance de Sumas y Saldos</a></li>
                        <li class="nav-item"><a class="nav-link" data-bs-toggle="tab"
                            href="#tab_mayor" role="tab">Mayor de una cuenta</a></li>
                    </ul>

                    <div class="tab-content">

                        <!-- ============ BALANCE ============ -->
                        <div class="tab-pane active" id="tab_balance" role="tabpanel">
                            <div class="card">
                                <div class="card-header d-flex flex-wrap align-items-center gap-3">
                                    <h5 class="card-title mb-0 me-auto">Balance de Sumas y Saldos</h5>
                                    <div class="form-check form-switch mb-0">
                                        <input class="form-check-input" type="checkbox" id="mb_solo_imp">
                                        <label class="form-check-label small" for="mb_solo_imp">Sólo cuentas imputables</label>
                                    </div>
                                    <div class="form-check form-switch mb-0">
                                        <input class="form-check-input" type="checkbox" id="mb_ver_vacias">
                                        <label class="form-check-label small" for="mb_ver_vacias">Ver las que no se movieron</label>
                                    </div>
                                    <button type="button" class="btn btn-light btn-sm" id="mb_csv">Bajar CSV</button>
                                </div>
                                <div class="card-body pt-2">
                                    <div class="table-responsive">
                                        <table class="table table-sm mb-0" id="mb_bal">
                                            <thead><tr>
                                                <th style="width:120px">Código</th>
                                                <th>Cuenta</th>
                                                <th class="text-end" style="width:140px">Debe</th>
                                                <th class="text-end" style="width:140px">Haber</th>
                                                <th class="text-end" style="width:140px">Saldo deudor</th>
                                                <th class="text-end" style="width:140px">Saldo acreedor</th>
                                            </tr></thead>
                                            <tbody id="mb_bal_cuerpo">
                                                <tr><td colspan="6" class="text-muted">Cargando…</td></tr>
                                            </tbody>
                                            <tfoot id="mb_bal_pie"></tfoot>
                                        </table>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <!-- ============ MAYOR ============ -->
                        <div class="tab-pane" id="tab_mayor" role="tabpanel">
                            <div class="card">
                                <div class="card-header d-flex flex-wrap align-items-center gap-2">
                                    <h5 class="card-title mb-0 me-auto">Mayor</h5>
                                    <select class="form-select form-select-sm" id="mb_cuenta" style="max-width:460px">
                                        <option value="">— elegí una cuenta —</option>
                                    </select>
                                </div>
                                <div class="card-body pt-2">
                                    <div id="mb_may_cab" class="mb-2 small text-muted"></div>
                                    <div class="table-responsive">
                                        <table class="table table-sm mb-0" id="mb_may">
                                            <thead><tr>
                                                <th style="width:70px">N°</th>
                                                <th style="width:100px">Fecha</th>
                                                <th>Concepto</th>
                                                <th class="text-end" style="width:140px">Debe</th>
                                                <th class="text-end" style="width:140px">Haber</th>
                                                <th class="text-end" style="width:150px">Saldo</th>
                                            </tr></thead>
                                            <tbody id="mb_may_cuerpo">
                                                <tr><td colspan="6" class="text-muted">Elegí una cuenta arriba.</td></tr>
                                            </tbody>
                                            <tfoot id="mb_may_pie"></tfoot>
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
    <script src="funciones_mayor.js?v=<?php echo @filemtime(__DIR__ . '/funciones_mayor.js'); ?>"></script>

<!-- AVISO DE SESION VENCIDA. Sin esto, con la sesion caida los controladores
     contestan 401 y la pantalla se queda cargando sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>
