<?php
/* Puerta de entrada del LIBRO DIARIO.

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
<title>Veterinaria | Libro Diario</title>
<?php require_once("../html/head.php"); ?>
<style>
  /* Los importes se comparan de un vistazo solo si estan alineados a la
     derecha y con fuente de ancho fijo: con fuente proporcional el '1' es
     mas angosto que el '8' y las columnas no cierran. */
  .ld-imp { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
            text-align: right; white-space: nowrap; }
  #ld_tabla td, #ld_tabla th { padding-top: .3rem; padding-bottom: .3rem; }
  #ld_tabla tr.ld-anulado td { opacity: .5; }
  #ld_tabla tr.ld-anulado .ld-concepto { text-decoration: line-through; }
  /* text-decoration se hereda y un hijo no la cancela: solo escapa con
     display:inline-block. */
  #ld_tabla tr.ld-anulado .badge { display: inline-block; text-decoration: none; }
  #ld_detalle td { padding: .25rem .5rem; }
  .ld-cuadra   { color: #0a7d3f; font-weight: 600; }
  .ld-nocuadra { color: #c0392b; font-weight: 600; }
  #ld_lineas select, #ld_lineas input { font-size: .85rem; }
</style>
</head>

<body>
    <div id="layout-wrapper">

<?php require_once("../html/header.php"); ?>
<?php require_once("../html/menu.php"); ?>

        <div class="main-content">
            <div class="page-content">
                <div class="container-fluid">

                    <div class="row">
                        <div class="col-12">
                            <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                                <h4 class="mb-sm-0">LIBRO DIARIO</h4>
                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Contabilidad</a></li>
                                        <li class="breadcrumb-item active">LIBRO DIARIO</li>
                                    </ol>
                                </div>
                            </div>
                        </div>
                    </div>

                    <input type="hidden" id="ld_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <div id="ld_aviso" class="alert d-none" role="alert"></div>
                    <div id="ld_problemas" class="alert alert-danger d-none" role="alert"></div>

                    <div class="card">
                        <div class="card-body py-2">
                            <div class="row gy-2 align-items-end">
                                <div class="col-6 col-md-2">
                                    <label class="form-label small mb-1" for="ld_desde">Desde</label>
                                    <input type="date" class="form-control form-control-sm" id="ld_desde">
                                </div>
                                <div class="col-6 col-md-2">
                                    <label class="form-label small mb-1" for="ld_hasta">Hasta</label>
                                    <input type="date" class="form-control form-control-sm" id="ld_hasta">
                                </div>
                                <div class="col-6 col-md-2">
                                    <label class="form-label small mb-1" for="ld_tipo">Tipo</label>
                                    <select class="form-select form-select-sm" id="ld_tipo">
                                        <option value="">Todos</option>
                                        <option value="DIARIO">Manuales</option>
                                        <option value="VENTA">Ventas</option>
                                        <option value="COMPRA">Compras</option>
                                        <option value="COBRO">Cobros</option>
                                        <option value="PAGO">Pagos</option>
                                        <option value="AJUSTE">Ajustes</option>
                                        <option value="REVERSO">Reversos</option>
                                        <option value="APERTURA">Apertura</option>
                                        <option value="CIERRE">Cierre</option>
                                    </select>
                                </div>
                                <div class="col-6 col-md-3">
                                    <label class="form-label small mb-1" for="ld_texto">Buscar</label>
                                    <input type="search" class="form-control form-control-sm" id="ld_texto"
                                           placeholder="concepto o número">
                                </div>
                                <div class="col-6 col-md-2">
                                    <div class="form-check form-switch">
                                        <input class="form-check-input" type="checkbox" id="ld_ver_anulados" checked>
                                        <label class="form-check-label small" for="ld_ver_anulados">Ver anulados</label>
                                    </div>
                                </div>
                                <div class="col-6 col-md-1 text-end">
                                    <button type="button" class="btn btn-primary btn-sm w-100" id="ld_nuevo">Nuevo</button>
                                </div>
                                <div class="col-12 col-md-2 text-end">
                                    <button type="button" class="btn btn-outline-primary btn-sm w-100" id="ld_generar">
                                        Generar automáticos <span class="badge bg-danger d-none" id="ld_pend">0</span>
                                    </button>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div class="card">
                        <div class="card-header d-flex align-items-center">
                            <h5 class="card-title mb-0 me-auto">Asientos</h5>
                            <span class="small text-muted" id="ld_resumen">—</span>
                        </div>
                        <div class="card-body pt-2">
                            <div class="table-responsive">
                                <table class="table table-sm align-middle mb-0" id="ld_tabla">
                                    <thead>
                                        <tr>
                                            <th style="width:70px">N°</th>
                                            <th style="width:100px">Fecha</th>
                                            <th style="width:90px">Tipo</th>
                                            <th>Concepto</th>
                                            <th style="width:130px" class="text-end">Importe</th>
                                            <th style="width:110px"></th>
                                        </tr>
                                    </thead>
                                    <tbody id="ld_cuerpo">
                                        <tr><td colspan="6" class="text-muted">Cargando…</td></tr>
                                    </tbody>
                                </table>
                            </div>
                        </div>
                    </div>

                </div>
            </div>

<?php require_once("../html/footer.php"); ?>
    </div>

<!-- ============ MODAL: NUEVO ASIENTO ============ -->
<div class="modal fade" id="ld_modal" tabindex="-1" aria-labelledby="ld_modal_titulo" aria-hidden="true">
  <div class="modal-dialog modal-xl modal-dialog-scrollable">
    <div class="modal-content">
      <div class="modal-header">
        <h5 class="modal-title" id="ld_modal_titulo">Nuevo asiento</h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>
      <div class="modal-body">

        <div id="ld_modal_aviso" class="alert alert-danger d-none" role="alert"></div>

        <div class="row gy-2 mb-3">
          <div class="col-md-3">
            <label class="form-label small mb-1" for="ld_f_fecha">Fecha</label>
            <input type="date" class="form-control form-control-sm" id="ld_f_fecha">
          </div>
          <div class="col-md-9">
            <label class="form-label small mb-1" for="ld_f_concepto">Concepto</label>
            <input type="text" class="form-control form-control-sm" id="ld_f_concepto"
                   maxlength="255" placeholder="Qué documenta este asiento">
          </div>
        </div>

        <table class="table table-sm align-middle mb-2">
          <thead>
            <tr>
              <th>Cuenta</th>
              <th style="width:22%">Detalle</th>
              <th style="width:140px" class="text-end">Debe</th>
              <th style="width:140px" class="text-end">Haber</th>
              <th style="width:40px"></th>
            </tr>
          </thead>
          <tbody id="ld_lineas"></tbody>
          <tfoot>
            <tr>
              <th colspan="2" class="text-end">Totales</th>
              <th class="ld-imp" id="ld_tot_debe">0</th>
              <th class="ld-imp" id="ld_tot_haber">0</th>
              <th></th>
            </tr>
            <tr>
              <th colspan="2" class="text-end">Diferencia</th>
              <th colspan="2" class="ld-imp" id="ld_diferencia">0</th>
              <th></th>
            </tr>
          </tfoot>
        </table>

        <button type="button" class="btn btn-light btn-sm" id="ld_agregar_linea">Agregar línea</button>

        <p class="text-muted small mt-3 mb-0">
          Un asiento no se edita ni se borra. Para corregirlo se hace el asiento
          contrario con <strong>Anular</strong> y después el correcto: los dos quedan
          a la vista, que es lo que exige el artículo 77 de la Ley 1034/83.
        </p>
      </div>
      <div class="modal-footer">
        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
        <button type="button" class="btn btn-primary" id="ld_grabar">Grabar asiento</button>
      </div>
    </div>
  </div>
</div>

<!-- ============ MODAL: GENERAR LOS AUTOMATICOS ============ -->
<div class="modal fade" id="ld_modal_gen" tabindex="-1" aria-labelledby="ld_gen_titulo" aria-hidden="true">
  <div class="modal-dialog modal-xl modal-dialog-scrollable">
    <div class="modal-content">
      <div class="modal-header">
        <h5 class="modal-title" id="ld_gen_titulo">Generar los asientos automáticos</h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>
      <div class="modal-body">

        <p class="text-muted small">
          Recorre las ventas, notas, facturas de proveedor y pagos que todavía no
          tienen asiento, y se los arma. <strong>Primero simula</strong>: lo que ves
          acá es exactamente lo que se va a grabar, armado con el mismo código.
          Un documento ya asentado nunca se asienta dos veces.
        </p>

        <div id="ld_gen_aviso" class="alert d-none" role="alert"></div>
        <div id="ld_gen_resumen" class="alert alert-light border d-none"></div>

        <div class="table-responsive">
          <table class="table table-sm align-middle mb-0">
            <thead><tr>
              <th style="width:130px">Qué pasaría</th>
              <th style="width:160px">Documento</th>
              <th>Detalle</th>
            </tr></thead>
            <tbody id="ld_gen_cuerpo">
              <tr><td colspan="3" class="text-muted">Simulando…</td></tr>
            </tbody>
          </table>
        </div>
      </div>
      <div class="modal-footer">
        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
        <button type="button" class="btn btn-light" id="ld_gen_simular">Volver a simular</button>
        <button type="button" class="btn btn-primary" id="ld_gen_hacer" disabled>Generar de verdad</button>
      </div>
    </div>
  </div>
</div>

<!-- ============ MODAL: VER UN ASIENTO ============ -->
<div class="modal fade" id="ld_modal_ver" tabindex="-1" aria-labelledby="ld_ver_titulo" aria-hidden="true">
  <div class="modal-dialog modal-lg modal-dialog-scrollable">
    <div class="modal-content">
      <div class="modal-header">
        <h5 class="modal-title" id="ld_ver_titulo">Asiento</h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>
      <div class="modal-body" id="ld_ver_cuerpo"></div>
      <div class="modal-footer">
        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      </div>
    </div>
  </div>
</div>

    <?php require_once("../html/js.php"); ?>
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
    <script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>
    <script src="funciones_asientos.js?v=<?php echo @filemtime(__DIR__ . '/funciones_asientos.js'); ?>"></script>

<!-- AVISO DE SESION VENCIDA. Sin esto, con la sesion caida los controladores
     contestan 401 y la pantalla se queda cargando sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>
