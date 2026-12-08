<?php
/* Puerta de entrada del CIERRE DE EJERCICIO.
   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML. */
require_once("../../conexion/conexion.php");
if (!isset($_SESSION["codusu"])) { header("Location: ../../index.php"); exit; }
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">
<head>
<title>Veterinaria | Cierre de Ejercicio</title>
<?php require_once("../html/head.php"); ?>
<style>
  .ci-imp { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
            text-align: right; white-space: nowrap; font-size: .85rem; }
  .ci-cod { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size:.8rem; }
  #ci_ejer td, #ci_ejer th, #ci_sim td, #ci_sim th { padding: .35rem .5rem; }
  #ci_ejer tr.elegido > td { background:#e2efe7; }
  #ci_ejer tr { cursor:pointer; }
  .ci-ok  { color:#0a7d3f; font-weight:600; }
  .ci-mal { color:#c0392b; font-weight:600; }
  .ci-tarjeta .valor { font-size:1.3rem; font-weight:600; line-height:1.1; }
  .ci-prob { font-size:.86rem; margin-bottom:.35rem; }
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
                            <h4 class="mb-sm-0">CIERRE DE EJERCICIO</h4>
                            <div class="page-title-right"><ol class="breadcrumb m-0">
                                <li class="breadcrumb-item"><a href="javascript: void(0);">Contabilidad</a></li>
                                <li class="breadcrumb-item active">CIERRE DE EJERCICIO</li>
                            </ol></div>
                        </div>
                    </div></div>

                    <input type="hidden" id="ci_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
                    <div id="ci_aviso" class="alert d-none" role="alert"></div>

                    <div class="alert alert-light border" role="alert">
                        Cerrar vacía las cuentas de ingresos, costos y gastos contra
                        <b>Resultado del Ejercicio</b>. Los saldos de activo, pasivo y
                        patrimonio no se tocan: siguen solos al año siguiente.
                        <b>No se borra nada</b>: el cierre es un asiento más, y reabrir
                        hace el asiento contrario.
                    </div>

                    <div class="card">
                        <div class="card-header"><h5 class="card-title mb-0">Ejercicios</h5></div>
                        <div class="card-body pt-2">
                            <div class="table-responsive">
                                <table class="table table-sm mb-0" id="ci_ejer">
                                    <thead><tr>
                                        <th>Ejercicio</th>
                                        <th style="width:110px">Desde</th>
                                        <th style="width:110px">Hasta</th>
                                        <th style="width:110px">Estado</th>
                                        <th class="text-end" style="width:100px">Asientos</th>
                                        <th style="width:150px">Cerrado el</th>
                                    </tr></thead>
                                    <tbody id="ci_ejer_cuerpo">
                                        <tr><td colspan="6" class="text-muted">Cargando…</td></tr>
                                    </tbody>
                                </table>
                            </div>
                        </div>
                    </div>

                    <!-- Todo lo de abajo aparece recién al elegir un ejercicio -->
                    <div id="ci_panel" class="d-none">

                        <div class="card ci-tarjeta"><div class="card-body">
                            <div class="row text-center gy-3">
                                <div class="col-6 col-md-3">
                                    <div class="valor ci-imp" id="ci_ing">—</div>
                                    <div class="small text-muted">ingresos</div>
                                </div>
                                <div class="col-6 col-md-3">
                                    <div class="valor ci-imp" id="ci_cos">—</div>
                                    <div class="small text-muted">costos</div>
                                </div>
                                <div class="col-6 col-md-3">
                                    <div class="valor ci-imp" id="ci_gas">—</div>
                                    <div class="small text-muted">gastos</div>
                                </div>
                                <div class="col-6 col-md-3">
                                    <div class="valor ci-imp" id="ci_res">—</div>
                                    <div class="small text-muted" id="ci_res_lbl">resultado</div>
                                </div>
                            </div>
                            <div class="small text-muted text-center mt-2">
                                va a parar a <b id="ci_cta">—</b>
                            </div>
                        </div></div>

                        <div class="card">
                            <div class="card-header d-flex flex-wrap align-items-center gap-2">
                                <h5 class="card-title mb-0 me-auto">Antes de cerrar</h5>
                                <button type="button" class="btn btn-light btn-sm" id="ci_bsim">Ver cómo quedaría</button>
                                <button type="button" class="btn btn-danger btn-sm" id="ci_bcerrar" disabled>Cerrar el ejercicio</button>
                                <button type="button" class="btn btn-warning btn-sm d-none" id="ci_breabrir">Reabrir</button>
                            </div>
                            <div class="card-body pt-2">
                                <div id="ci_problemas"><p class="text-muted mb-0">Elegí un ejercicio arriba.</p></div>
                            </div>
                        </div>

                        <div class="card d-none" id="ci_card_sim">
                            <div class="card-header"><h5 class="card-title mb-0">
                                Así quedaría el asiento de cierre <span class="small text-muted">(no se grabó nada)</span>
                            </h5></div>
                            <div class="card-body pt-2">
                                <div class="table-responsive">
                                    <table class="table table-sm mb-0" id="ci_sim">
                                        <thead><tr>
                                            <th style="width:120px">Código</th>
                                            <th>Cuenta</th>
                                            <th class="text-end" style="width:150px">Debe</th>
                                            <th class="text-end" style="width:150px">Haber</th>
                                        </tr></thead>
                                        <tbody id="ci_sim_cuerpo"></tbody>
                                        <tfoot id="ci_sim_pie"></tfoot>
                                    </table>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div class="card">
                        <div class="card-header d-flex flex-wrap align-items-center gap-2">
                            <h5 class="card-title mb-0 me-auto">Pasar el resultado a Resultados Acumulados</h5>
                            <input type="date" class="form-control form-control-sm" id="ci_fdist" style="max-width:170px">
                            <button type="button" class="btn btn-light btn-sm" id="ci_bdsim">Ver cómo quedaría</button>
                            <button type="button" class="btn btn-primary btn-sm" id="ci_bdist">Pasarlo</button>
                        </div>
                        <div class="card-body pt-2">
                            <p class="small text-muted mb-2">
                                Se hace <b>después</b> de cerrar, con fecha del ejercicio nuevo. Si no se
                                hace, el año que viene «Resultado del Ejercicio» va a tener dos
                                resultados sumados. Lo que se reparta a los socios o vaya a reserva
                                legal es un asiento aparte, porque depende de una decisión.
                            </p>
                            <div id="ci_dist"></div>
                        </div>
                    </div>

                </div>
            </div>
<?php require_once("../html/footer.php"); ?>
    </div>
    <?php require_once("../html/js.php"); ?>
    <script src="funciones_cierre.js?v=<?php echo @filemtime(__DIR__ . '/funciones_cierre.js'); ?>"></script>

<!-- AVISO DE SESION VENCIDA. Sin esto, con la sesion caida los controladores
     contestan 401 y la pantalla se queda cargando sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>
