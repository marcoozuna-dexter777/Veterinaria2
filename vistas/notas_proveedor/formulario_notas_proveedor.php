<?php
/* Fragmento: lo incluye vistas/notas_proveedor/index.php. Pedido directo por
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

$cat_np = new Catalogos();

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalnp .req::after { content:" *"; color:#dc2626; }
  #np_prov_resultados { z-index:6; width:100%; max-height:22rem; overflow:auto; }
  #modalnp table td, #modalnp table th { font-size:.85rem; vertical-align:middle; }
  #modalnp input.num { text-align:right; }

  .ficha { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.8rem 1rem; }
  .ficha .dato { display:inline-block; margin-right:1.4rem; }
  .ficha .dato small { display:block; color:#6b7280; font-size:.72rem; }

  .totales { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.7rem 1rem; }
  .totales .linea { display:flex; justify-content:space-between; font-size:.9rem; }
  .totales .grande { font-size:1.25rem; font-weight:700; border-top:1px solid #cbd5e1;
                     margin-top:.4rem; padding-top:.4rem; }
</style>

<div id="modalnp" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="np_titulo">Cargar nota del proveedor</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="np_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="np_codprov" value=""/>
      <input type="hidden" id="np_codigo_moneda" value=""/>

      <div id="np_aviso" class="alert small" style="display:none"></div>

      <div class="row g-3 mb-3">
        <div class="col-md-2">
          <label class="form-label req" for="np_f_clase">Clase</label>
          <select class="form-select" id="np_f_clase">
            <option value="CREDITO">De crédito</option>
            <option value="DEBITO">De débito</option>
          </select>
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="np_f_motivo">Motivo</label>
          <select class="form-select" id="np_f_motivo"></select>
        </div>

        <div class="col-md-4 position-relative">
          <label class="form-label req" for="np_prov_buscar">Proveedor</label>
          <input type="text" class="form-control" id="np_prov_buscar"
                 placeholder="Nombre, RUC o teléfono…">
          <div id="np_prov_resultados" class="list-group position-absolute"></div>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="np_f_fecha">Fecha de la nota</label>
          <input type="date" class="form-control" id="np_f_fecha">
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="np_numero">Número de la nota</label>
          <input type="text" class="form-control" id="np_numero" maxlength="30"
                 placeholder="001-001-0000123">
          <div class="pista">El que trae el comprobante del proveedor.</div>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="np_timbrado">Timbrado</label>
          <input type="text" class="form-control" id="np_timbrado" maxlength="20">
          <div class="pista">El del proveedor, no el nuestro.</div>
        </div>

        <div class="col-md-6">
          <label class="form-label" for="np_factura">Factura que corrige</label>
          <select class="form-select" id="np_factura"><option value="">Ninguna (crédito suelto)</option></select>
          <div class="pista">La nota se resta del saldo de esa factura.</div>
        </div>
      </div>

      <div class="ficha mb-3" id="np_ficha" style="display:none"></div>

      <!-- ============================================================
           DEVOLUCION: sale mercaderia del deposito
           ============================================================ -->
      <div id="np_bloque_devolucion" style="display:none">
        <div class="row g-2 mb-2">
          <div class="col-md-4">
            <label class="form-label small mb-1 req" for="np_almacen">Sale del depósito</label>
            <select class="form-select form-select-sm" id="np_almacen">
              <option value="">Elegí…</option>
              <?php opciones($cat_np->almacenes()); ?>
            </select>
          </div>
          <div class="col-md-8 d-flex align-items-end">
            <div class="pista">
              Si no elegís lote, sale por <b>FEFO</b> (el que vence antes). Cuando devolvés un lote fallado
              en particular, elegilo en la línea.
            </div>
          </div>
        </div>

        <h6 class="mb-2">Qué se devuelve</h6>
        <div class="table-responsive">
          <table class="table table-sm" id="tabla_np_dev">
            <thead class="table-light">
              <tr>
                <th style="width:2.5rem"></th>
                <th>Producto</th>
                <th class="text-end">Recibido</th>
                <th class="text-end">Se puede devolver</th>
                <th class="text-end">Hay</th>
                <th class="text-end" style="width:8rem">Devuelve</th>
                <th class="text-end" style="width:9rem">Precio</th>
                <th style="width:12rem">Lote</th>
                <th class="text-end">Importe</th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista" id="np_pie_dev">Elegí la factura para ver lo que se recibió.</div>
      </div>

      <!-- ============================================================
           CONCEPTOS
           ============================================================ -->
      <div id="np_bloque_conceptos" style="display:none">
        <div class="d-flex align-items-center mb-2">
          <h6 class="mb-0">Conceptos</h6>
          <button type="button" class="btn btn-sm btn-soft-primary ms-auto" id="np_btn_concepto">
            + agregar concepto
          </button>
        </div>
        <div class="table-responsive">
          <table class="table table-sm" id="tabla_np_con">
            <thead class="table-light">
              <tr>
                <th style="min-width:18rem">Concepto</th>
                <th class="text-end" style="width:10rem">Importe</th>
                <th style="width:8rem">IVA</th>
                <th style="width:3rem"></th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista" id="np_pie_con">Todavía no cargaste nada.</div>
      </div>

      <hr>

      <div class="row g-3">
        <div class="col-md-8">
          <label class="form-label" for="np_observacion">Observación</label>
          <textarea class="form-control" id="np_observacion" maxlength="255" style="min-height:4.5rem"></textarea>
        </div>
        <div class="col-md-4">
          <div class="totales">
            <div class="linea"><span>Exento</span><b id="np_t_exento">0</b></div>
            <div class="linea"><span>IVA</span><b id="np_t_iva">0</b></div>
            <div class="linea grande"><span>Total</span><b id="np_t_total">0</b></div>
          </div>
          <div class="pista mt-1">Vista previa: los totales que valen los calcula la base.</div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-success btn-lg" id="np_btn_guardar">Guardar la nota</button>
    </div>
    </form>
  </div>
</div>
</div>
