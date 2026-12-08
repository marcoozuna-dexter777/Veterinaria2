<?php
/* Puerta de entrada de las RETENCIONES SUFRIDAS.
   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML. */
require_once("../../conexion/conexion.php");
if (!isset($_SESSION["codusu"])) { header("Location: ../../index.php"); exit; }
if (!isset($_SESSION["csrf"])) { $_SESSION["csrf"] = bin2hex(random_bytes(32)); }
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">
<head>
<title>Veterinaria | Retenciones Sufridas</title>
<?php require_once("../html/head.php"); ?>
<style>
  .rt-imp { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
            text-align: right; white-space: nowrap; font-size: .85rem; }
  .rt-cod { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size:.8rem; }
  #rt_tab td, #rt_tab th { padding: .35rem .5rem; }
  #rt_tab tr.anul td { opacity:.5; text-decoration: line-through; }
  .rt-tarjeta .valor { font-size:1.3rem; font-weight:600; line-height:1.1; }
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
                            <h4 class="mb-sm-0">RETENCIONES SUFRIDAS</h4>
                            <div class="page-title-right"><ol class="breadcrumb m-0">
                                <li class="breadcrumb-item"><a href="javascript: void(0);">Contabilidad</a></li>
                                <li class="breadcrumb-item active">RETENCIONES SUFRIDAS</li>
                            </ol></div>
                        </div>
                    </div></div>

                    <input type="hidden" id="rt_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
                    <div id="rt_aviso" class="alert d-none" role="alert"></div>

                    <div class="alert alert-light border" role="alert">
                        Cuando un cliente que es <b>agente de retención</b> te paga, te retiene
                        parte del IVA y a veces del IRE, lo deposita él en la DNIT y te entrega
                        un comprobante. Eso <b>no es una pérdida</b>: es impuesto que ya pagaste,
                        y se descuenta en la declaración mensual. Cargá acá cada comprobante que
                        te entreguen.
                    </div>

                    <div class="card"><div class="card-body py-2">
                        <div class="row gy-2 align-items-end">
                            <div class="col-6 col-md-2">
                                <label class="form-label small mb-1" for="rt_desde">Desde</label>
                                <input type="date" class="form-control form-control-sm" id="rt_desde">
                            </div>
                            <div class="col-6 col-md-2">
                                <label class="form-label small mb-1" for="rt_hasta">Hasta</label>
                                <input type="date" class="form-control form-control-sm" id="rt_hasta">
                            </div>
                            <div class="col-12 col-md-3">
                                <label class="form-label small mb-1" for="rt_fcliente">Cliente</label>
                                <select class="form-select form-select-sm" id="rt_fcliente">
                                    <option value="">— todos —</option>
                                </select>
                            </div>
                            <div class="col-12 col-md-3">
                                <label class="form-label small mb-1" for="rt_texto">Buscar</label>
                                <input type="text" class="form-control form-control-sm" id="rt_texto"
                                       placeholder="comprobante, cliente o RUC">
                            </div>
                            <div class="col-12 col-md-2">
                                <div class="form-check form-switch mb-0">
                                    <input class="form-check-input" type="checkbox" id="rt_ver_anul" checked>
                                    <label class="form-check-label small" for="rt_ver_anul">Ver anuladas</label>
                                </div>
                            </div>
                        </div>
                    </div></div>

                    <div class="card rt-tarjeta"><div class="card-body">
                        <div class="row text-center gy-3">
                            <div class="col-4">
                                <div class="valor rt-imp" id="rt_t_iva">—</div>
                                <div class="small text-muted">IVA retenido</div>
                            </div>
                            <div class="col-4">
                                <div class="valor rt-imp" id="rt_t_ire">—</div>
                                <div class="small text-muted">IRE retenido</div>
                            </div>
                            <div class="col-4">
                                <div class="valor rt-imp" id="rt_t_tot">—</div>
                                <div class="small text-muted">total del período<br>
                                    <span style="font-size:.75rem">sin contar las anuladas</span></div>
                            </div>
                        </div>
                    </div></div>

                    <div class="card">
                        <div class="card-header d-flex flex-wrap align-items-center gap-2">
                            <h5 class="card-title mb-0 me-auto">Comprobantes</h5>
                            <button type="button" class="btn btn-primary btn-sm" id="rt_nuevo">Cargar un comprobante</button>
                        </div>
                        <div class="card-body pt-2">
                            <div class="table-responsive">
                                <table class="table table-sm mb-0" id="rt_tab">
                                    <thead><tr>
                                        <th style="width:140px">Comprobante</th>
                                        <th style="width:100px">Fecha</th>
                                        <th>Cliente</th>
                                        <th style="width:100px">Venta</th>
                                        <th class="text-end" style="width:120px">IVA</th>
                                        <th class="text-end" style="width:120px">IRE</th>
                                        <th class="text-end" style="width:130px">Total</th>
                                        <th style="width:90px">Asiento</th>
                                        <th style="width:80px"></th>
                                    </tr></thead>
                                    <tbody id="rt_cuerpo">
                                        <tr><td colspan="9" class="text-muted">Cargando…</td></tr>
                                    </tbody>
                                </table>
                            </div>
                        </div>
                    </div>

                </div>
            </div>
<?php require_once("../html/footer.php"); ?>
    </div>

<!-- ============ EL FORMULARIO ============ -->
<div class="modal fade" id="rt_modal" tabindex="-1" aria-hidden="true">
  <div class="modal-dialog modal-lg">
    <div class="modal-content">
      <div class="modal-header">
        <h5 class="modal-title">Cargar un comprobante de retención</h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>
      <div class="modal-body">
        <div id="rt_mod_aviso" class="alert alert-danger d-none" role="alert"></div>
        <div class="row gy-3">
          <div class="col-12 col-md-5">
            <label class="form-label" for="rt_numero">N° de comprobante *</label>
            <input type="text" class="form-control" id="rt_numero" maxlength="40">
            <div class="form-text">El que figura en el papel que te dio el cliente.</div>
          </div>
          <div class="col-12 col-md-3">
            <label class="form-label" for="rt_fecha">Fecha *</label>
            <input type="date" class="form-control" id="rt_fecha">
          </div>
          <div class="col-12 col-md-4">
            <label class="form-label" for="rt_cliente">Cliente *</label>
            <select class="form-select" id="rt_cliente">
              <option value="">— elegí —</option>
            </select>
          </div>
          <div class="col-12">
            <label class="form-label" for="rt_venta">Venta (opcional)</label>
            <select class="form-select" id="rt_venta">
              <option value="">— no atarlo a ninguna venta —</option>
            </select>
            <div class="form-text">A veces un comprobante cubre varias facturas; en ese caso dejalo vacío.</div>
          </div>
          <div class="col-6 col-md-4">
            <label class="form-label" for="rt_iva">IVA retenido</label>
            <input type="text" class="form-control rt-imp" id="rt_iva" placeholder="0">
          </div>
          <div class="col-6 col-md-4">
            <label class="form-label" for="rt_ire">IRE retenido</label>
            <input type="text" class="form-control rt-imp" id="rt_ire" placeholder="0">
          </div>
          <div class="col-12 col-md-4">
            <label class="form-label">Total</label>
            <div class="form-control-plaintext rt-imp fw-bold" id="rt_total">0</div>
          </div>
          <div class="col-12">
            <label class="form-label" for="rt_obs">Observación</label>
            <input type="text" class="form-control" id="rt_obs" maxlength="255">
          </div>
        </div>
      </div>
      <div class="modal-footer">
        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
        <button type="button" class="btn btn-primary" id="rt_guardar">Guardar y asentar</button>
      </div>
    </div>
  </div>
</div>

    <?php require_once("../html/js.php"); ?>
    <script src="funciones_retenciones.js?v=<?php echo @filemtime(__DIR__ . '/funciones_retenciones.js'); ?>"></script>

<!-- AVISO DE SESION VENCIDA. Sin esto, con la sesion caida los controladores
     contestan 401 y la pantalla se queda cargando sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>
