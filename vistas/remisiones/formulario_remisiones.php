<?php
/* Fragmento: lo incluye vistas/remisiones/index.php. Pedido directo por URL no
   tiene conexion.php cargado y moriria con un fatal que XAMPP imprime con la
   ruta absoluta del servidor. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

$cat_rm = new Catalogos();

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalrm .req::after, #modalfact .req::after { content:" *"; color:#dc2626; }
  #rm_venta_resultados, #rm_prod_resultados { z-index:6; width:100%; max-height:22rem; overflow:auto; }
  #modalrm table td, #modalrm table th,
  #modalfact table td, #modalfact table th { font-size:.85rem; vertical-align:middle; }
  #modalrm input.num, #modalfact input.num { text-align:right; }

  .ficha { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.8rem 1rem; }
  .ficha .dato { display:inline-block; margin-right:1.4rem; }
  .ficha .dato small { display:block; color:#6b7280; font-size:.72rem; }

  .totales { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.7rem 1rem; }
  .totales .linea { display:flex; justify-content:space-between; font-size:.9rem; }
  .totales .grande { font-size:1.25rem; font-weight:700; border-top:1px solid #cbd5e1;
                     margin-top:.4rem; padding-top:.4rem; }
</style>

<!-- =========================================================================
     EMITIR UNA REMISION
     ========================================================================= -->
<div id="modalrm" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="rm_titulo">Emitir nota de remisión</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="rm_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="rm_codigo_venta" value=""/>
      <input type="hidden" id="rm_codclie" value=""/>

      <div id="rm_aviso" class="alert small" style="display:none"></div>

      <div class="row g-3 mb-3">
        <div class="col-md-3">
          <label class="form-label req" for="rm_f_origen">Qué se remite</label>
          <select class="form-select" id="rm_f_origen">
            <option value="DE_VENTA">Lo de una venta ya hecha</option>
            <option value="INDEPENDIENTE">Mercadería que se factura después</option>
          </select>
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="rm_f_motivo">Motivo del traslado</label>
          <select class="form-select" id="rm_f_motivo">
            <option value="VENTA">Venta</option>
            <option value="TRASLADO">Traslado</option>
            <option value="CONSIGNACION">Consignación</option>
            <option value="DEVOLUCION">Devolución</option>
            <option value="REPARACION">Reparación</option>
            <option value="EXPOSICION">Exposición</option>
          </select>
        </div>

        <div class="col-md-2">
          <label class="form-label" for="rm_f_fecha">Fecha</label>
          <input type="date" class="form-control" id="rm_f_fecha">
        </div>
        <div class="col-md-2">
          <label class="form-label" for="rm_f_traslado">Sale el</label>
          <input type="date" class="form-control" id="rm_f_traslado">
        </div>
        <div class="col-md-2">
          <label class="form-label" for="rm_timbrado">Punto</label>
          <select class="form-select" id="rm_timbrado"><option value="">—</option></select>
        </div>
      </div>

      <!-- De una venta -->
      <div class="row g-3 mb-3" id="rm_bloque_venta">
        <div class="col-md-6 position-relative">
          <label class="form-label req" for="rm_venta_buscar">Venta</label>
          <input type="text" class="form-control" id="rm_venta_buscar"
                 placeholder="Nº de venta, cliente o documento…">
          <div id="rm_venta_resultados" class="list-group position-absolute"></div>
        </div>
        <div class="col-md-6 d-flex align-items-end">
          <div class="pista">
            El stock <b>ya salió con la venta</b>: esta remisión solo documenta el traslado, no mueve nada.
          </div>
        </div>
      </div>

      <!-- Independiente -->
      <div class="row g-3 mb-3" id="rm_bloque_indep" style="display:none">
        <div class="col-md-3">
          <label class="form-label req" for="rm_almacen">Sale del depósito</label>
          <select class="form-select" id="rm_almacen">
            <option value="">Elegí…</option>
            <?php opciones($cat_rm->almacenes()); ?>
          </select>
        </div>
        <div class="col-md-4 position-relative">
          <label class="form-label" for="rm_prod_buscar">Agregar producto</label>
          <input type="text" class="form-control" id="rm_prod_buscar" disabled
                 placeholder="Elegí primero el depósito…">
          <div id="rm_prod_resultados" class="list-group position-absolute"></div>
        </div>
        <div class="col-md-5 d-flex align-items-end">
          <div class="pista">
            La mercadería <b>sale del depósito al emitir</b> esta remisión. Cuando se facture, la venta no
            va a descontar de nuevo.
          </div>
        </div>
      </div>

      <div class="ficha mb-3" id="rm_ficha" style="display:none"></div>

      <h6 class="mb-2">Qué viaja</h6>
      <div class="table-responsive">
        <table class="table table-sm" id="tabla_rm_det">
          <thead class="table-light">
            <tr>
              <th style="width:2.5rem" id="rm_th_check"></th>
              <th>Producto</th>
              <th class="text-end" id="rm_th_vendido">Vendido</th>
              <th class="text-end" id="rm_th_falta">Falta remitir</th>
              <th class="text-end" style="width:8rem">Cantidad</th>
              <th class="text-end" style="width:9rem">Precio</th>
              <th style="width:3rem" id="rm_th_quitar"></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista" id="rm_pie_det">Buscá la venta para ver sus líneas.</div>

      <hr>

      <h6 class="mb-2">El transporte</h6>
      <div class="row g-3">
        <div class="col-md-6">
          <label class="form-label" for="rm_partida">Dirección de partida</label>
          <input type="text" class="form-control" id="rm_partida" maxlength="200">
        </div>
        <div class="col-md-6">
          <label class="form-label" for="rm_llegada">Dirección de llegada</label>
          <input type="text" class="form-control" id="rm_llegada" maxlength="200">
        </div>
        <div class="col-md-4">
          <label class="form-label" for="rm_transportista">Transportista</label>
          <input type="text" class="form-control" id="rm_transportista" maxlength="120">
        </div>
        <div class="col-md-2">
          <label class="form-label" for="rm_ruc">RUC</label>
          <input type="text" class="form-control" id="rm_ruc" maxlength="20">
        </div>
        <div class="col-md-2">
          <label class="form-label" for="rm_chapa">Chapa</label>
          <input type="text" class="form-control" id="rm_chapa" maxlength="20">
        </div>
        <div class="col-md-2">
          <label class="form-label" for="rm_conductor">Conductor</label>
          <input type="text" class="form-control" id="rm_conductor" maxlength="120">
        </div>
        <div class="col-md-2">
          <label class="form-label" for="rm_doc_conductor">Documento</label>
          <input type="text" class="form-control" id="rm_doc_conductor" maxlength="20">
        </div>
        <div class="col-12">
          <label class="form-label" for="rm_observacion">Observación</label>
          <input type="text" class="form-control" id="rm_observacion" maxlength="255">
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-success btn-lg" id="rm_btn_guardar">Emitir e imprimir</button>
    </div>
    </form>
  </div>
</div>
</div>


<!-- =========================================================================
     FACTURAR REMISIONES INDEPENDIENTES

     La mercaderia ya salio: la venta se registra SIN mover stock.
     ========================================================================= -->
<div id="modalfact" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[90vw] tw-h-[92vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="fact_titulo">Facturar remisión</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="fact_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(92vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="fact_remisiones" value=""/>
      <input type="hidden" id="fact_codclie" value=""/>
      <input type="hidden" id="fact_almacen" value=""/>

      <div id="fact_aviso" class="alert small" style="display:none"></div>

      <!-- ELEGIR EL CLIENTE CUANDO LA REMISION NO LO TRAE

           Una remision independiente se emite sin cliente -un traslado entre
           depositos no tiene a quien facturarle-, pero facturarla si lo
           necesita. Antes esto era un callejon sin salida: la mercaderia ya
           habia salido y la pantalla decia "no se puede facturar sin
           cliente" sin ofrecer ninguna forma de ponerlo. Se elige aca, en el
           momento en que hace falta. -->
      <div id="fact_cliente_caja" class="mb-3" style="display:none">
        <label class="form-label" for="fact_cli_buscar">Cliente al que se le factura</label>
        <div class="position-relative">
          <input type="text" class="form-control" id="fact_cli_buscar"
                 placeholder="Nombre, documento o teléfono…" autocomplete="off">
          <div id="fact_cli_resultados" class="list-group position-absolute w-100"
               style="z-index:1060; max-height:220px; overflow-y:auto"></div>
        </div>
        <div class="form-text">
          La remisión se emitió sin cliente. Elegí a quién se le factura.
        </div>
      </div>

      <div class="alert alert-info small">
        La mercadería <b>ya salió</b> con la remisión, así que esta factura <b>no descuenta stock</b>.
        La remisión queda marcada como FACTURADA.
      </div>

      <div class="ficha mb-3" id="fact_ficha"></div>

      <h6 class="mb-2">Qué se factura</h6>
      <div class="table-responsive">
        <table class="table table-sm" id="tabla_fact">
          <thead class="table-light">
            <tr>
              <th>Producto</th>
              <th class="text-end" style="width:8rem">Cantidad</th>
              <th class="text-end" style="width:10rem">Precio</th>
              <th class="text-end" style="width:9rem">Descuento</th>
              <th>IVA</th>
              <th class="text-end">Importe</th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista" id="fact_pie"></div>

      <hr>

      <div class="row g-3">
        <div class="col-md-8">
          <h6 class="mb-2">Cómo se cobra</h6>
          <div class="row g-2">
            <div class="col-md-5">
              <label class="form-label small mb-1 req" for="fact_tipo_cobro">Forma de cobro</label>
              <!-- Las formas de cobro las carga el JS desde el controlador,
                   igual que el punto de venta: tipo_cobros no esta en
                   Catalogos y duplicar la consulta aca seria un segundo
                   lugar donde mantenerla. -->
              <select class="form-select form-select-sm" id="fact_tipo_cobro">
                <option value="">Elegí…</option>
              </select>
            </div>
            <div class="col-md-4">
              <label class="form-label small mb-1" for="fact_referencia">Referencia</label>
              <input type="text" class="form-control form-control-sm" id="fact_referencia" maxlength="60"
                     placeholder="Nº de cheque, transferencia…">
            </div>
            <div class="col-md-3">
              <label class="form-label small mb-1" for="fact_fecha">Fecha</label>
              <input type="date" class="form-control form-control-sm" id="fact_fecha">
            </div>
            <div class="col-12">
              <label class="form-label small mb-1" for="fact_observacion">Observación</label>
              <input type="text" class="form-control form-control-sm" id="fact_observacion" maxlength="255">
            </div>
          </div>
          <div class="pista mt-2">
            La venta se cobra entera en el acto: lo cobrado tiene que dar <b>exactamente</b> el total.
          </div>
        </div>

        <div class="col-md-4">
          <div class="totales">
            <div class="linea"><span>Exento</span><b id="fact_t_exento">0</b></div>
            <div class="linea"><span>IVA</span><b id="fact_t_iva">0</b></div>
            <div class="linea grande"><span>Total</span><b id="fact_t_total">0</b></div>
          </div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-success btn-lg" id="fact_btn_guardar">Facturar</button>
    </div>
    </form>
  </div>
</div>
</div>
