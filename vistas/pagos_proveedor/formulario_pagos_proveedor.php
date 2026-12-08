<?php
/* Fragmento: lo incluye vistas/pagos_proveedor/index.php. Pedido directo por
   URL no tiene conexion.php cargado y moriria con un fatal que XAMPP imprime
   con la ruta absoluta del servidor. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalpag .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modalpag .kpi small { display:block; color:#6b7280; }
  #modalpag .kpi b { font-size:1.05rem; }
  #modalpag .req::after { content:" *"; color:#dc2626; }
  .pista { font-size:.8rem; color:#64748b; }

  #modalpag table td, #modalpag table th { font-size:.85rem; vertical-align:middle; }
  #tabla_pendientes input.aplicar { width:9rem; text-align:right; }

  #pag_prov_resultados { z-index:6; width:100%; max-height:20rem; overflow:auto; }

  #modalpag .total-grande { font-size:2rem; font-weight:700; line-height:1.1; }

  /* Las palabras acompanan al color: VENCIDA se lee, no solo se ve. */
  .fila-vencida { background:#fee2e2; }
  .txt-vencida  { color:#b91c1c; font-weight:600; }
  .txt-pronto   { color:#b45309; }
</style>

<div id="modalpag" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="pag_titulo">Pago a proveedor</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="pag_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="codigo_pago" value=""/>
      <input type="hidden" id="pag_numero" value=""/>

      <div id="pag_aviso" class="alert small" style="display:none"></div>

      <!-- ============================================================
           CABECERA
           ============================================================ -->
      <div class="row g-3 mb-3">

        <div class="col-md-4 position-relative">
          <label class="form-label req" for="pag_prov_buscar">Proveedor</label>
          <input type="text" class="form-control" id="pag_prov_buscar"
                 placeholder="Nombre, RUC o teléfono…">
          <div id="pag_prov_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="pag_codprov" value=""/>
          <div class="pista" id="pag_prov_elegido">—</div>
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="codigo_tipo_pago">Forma de pago</label>
          <select class="form-select" id="codigo_tipo_pago"></select>
        </div>

        <div class="col-md-2">
          <label class="form-label" for="pag_fecha">Fecha</label>
          <input type="date" class="form-control" id="pag_fecha">
        </div>

        <div class="col-md-3">
          <label class="form-label" for="referencia">Referencia</label>
          <input type="text" class="form-control" id="referencia" maxlength="60"
                 placeholder="nº de transferencia, de cheque…">
        </div>
      </div>

      <!-- ============================================================
           LO QUE SE LE DEBE

           El importe del pago NO se escribe: es la suma de lo que se
           aplica a cada factura, y lo recalcula el procedimiento en la
           base. Aca solo se decide cuanto va a cada una.
           ============================================================ -->
      <div class="d-flex align-items-center mb-2">
        <h6 class="mb-0">Facturas pendientes</h6>
        <div class="ms-auto d-flex gap-2 align-items-center">
          <label class="form-label small mb-0" for="pag_repartir">Tengo para pagar</label>
          <input type="number" class="form-control form-control-sm" id="pag_repartir"
                 style="width:11rem" min="0" step="any" placeholder="importe">
          <button type="button" class="btn btn-sm btn-soft-primary" id="pag_btn_repartir">
            Repartir desde la más vieja
          </button>
          <button type="button" class="btn btn-sm btn-light" id="pag_btn_limpiar">Limpiar</button>
        </div>
      </div>

      <div class="table-responsive">
        <table class="table table-sm table-hover" id="tabla_pendientes">
          <thead class="table-light">
            <tr>
              <th>Nº factura</th>
              <th>Fecha</th>
              <th>Vence</th>
              <th>Situación</th>
              <th>Moneda</th>
              <th class="text-end">Total</th>
              <th class="text-end">Saldo</th>
              <th class="text-end">A pagar</th>
              <th></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista" id="pag_pie">Elegí un proveedor para ver lo que se le debe.</div>

      <!-- ============================================================
           TOTALES
           ============================================================ -->
      <div class="row g-3 mt-3">
        <div class="col-md-4">
          <div class="kpi">
            <small>TOTAL DEL PAGO</small>
            <div class="total-grande" id="pag_k_total">0</div>
          </div>
          <div class="pista mt-1">
            Es la suma de la columna <b>A pagar</b>. No se escribe a mano:
            lo vuelve a calcular la base.
          </div>
        </div>
        <div class="col-md-4">
          <div class="kpi"><small>Facturas que se tocan</small><b id="pag_k_facturas">0</b></div>
          <div class="kpi mt-2"><small>Deuda total del proveedor</small><b id="pag_k_deuda">—</b></div>
        </div>
        <div class="col-md-4">
          <div class="kpi"><small>Queda debiendo</small><b id="pag_k_queda">—</b></div>
          <div class="mt-2">
            <label class="form-label small mb-1" for="pag_observacion">Observación</label>
            <input type="text" class="form-control form-control-sm" id="pag_observacion" maxlength="255">
          </div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="pag_btn_anular"  style="display:none">Anular</button>
      <button type="button" class="btn btn-success btn-lg" id="pag_btn_guardar">REGISTRAR EL PAGO</button>
    </div>
    </form>
  </div>
</div>
</div>
