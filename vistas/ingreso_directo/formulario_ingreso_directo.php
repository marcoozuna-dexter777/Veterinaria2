<?php
/* Fragmento: lo incluye vistas/ingreso_directo/index.php. Pedido directo
   por URL no tiene conexion.php cargado y moriria con un fatal que XAMPP
   imprime con la ruta absoluta del servidor. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

$cat_ing = new Catalogos();
?>

<div id="modaling" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="ing_titulo">Ingreso de mercadería</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="ing_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" id="codigo_recepcion" value=""/>
      <input type="hidden" id="ing_numero" value=""/>

      <div id="ing_aviso" class="alert small" style="display:none"></div>

      <!-- ============================================================
           CABECERA
           ============================================================ -->
      <div class="row g-3 mb-3">

        <div class="col-md-4 position-relative">
          <label class="form-label req" for="ing_prov_buscar">Proveedor</label>
          <input type="text" class="form-control" id="ing_prov_buscar"
                 placeholder="Nombre, RUC o teléfono…">
          <div id="ing_prov_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="ing_codprov" value=""/>
          <div class="pista" id="ing_prov_elegido">—</div>
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="ing_almacen">Depósito</label>
          <select class="form-select" id="ing_almacen">
            <option value="">Elegí…</option>
            <?php opciones($cat_ing->almacenes()); ?>
          </select>
          <div class="pista">Ahí entra la mercadería.</div>
        </div>

        <div class="col-md-2">
          <label class="form-label" for="ing_fecha">Fecha</label>
          <input type="date" class="form-control" id="ing_fecha">
        </div>

        <div class="col-md-3">
          <label class="form-label" for="ing_remito">Remito o factura</label>
          <input type="text" class="form-control" id="ing_remito" maxlength="30">
          <div class="pista">El papel con el que vino.</div>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="ing_moneda">Moneda</label>
          <select class="form-select" id="ing_moneda"></select>
          <div class="pista">En la que están los precios de abajo.</div>
        </div>

        <div class="col-md-9">
          <label class="form-label" for="ing_observacion">Observación</label>
          <input type="text" class="form-control" id="ing_observacion" maxlength="255">
        </div>
      </div>

      <!-- ============================================================
           PRODUCTOS
           ============================================================ -->
      <div class="row g-2 mb-2">
        <div class="col-md-8 position-relative">
          <label class="form-label mb-1" for="ing_prod_buscar">Agregar producto</label>
          <input type="text" class="form-control" id="ing_prod_buscar" disabled
                 placeholder="Nombre, código de barras o código…">
          <div id="ing_prod_resultados" class="list-group position-absolute"></div>
        </div>
        <div class="col-md-4 d-flex align-items-end">
          <div class="pista">
            Elegí primero el depósito. El precio se propone con el último costo conocido;
            cambialo por el de esta compra.
          </div>
        </div>
      </div>

      <div class="table-responsive">
        <table class="table table-sm table-hover" id="tabla_ing_lineas">
          <thead class="table-light">
            <tr>
              <th>Producto</th>
              <th>Unidad</th>
              <th class="text-end" style="width:7rem">Cantidad</th>
              <th class="text-end" style="width:9rem">Precio unit.</th>
              <th style="width:10rem">Lote</th>
              <th style="width:10rem">Vence</th>
              <th class="text-end" style="width:10rem">Total</th>
              <th style="width:3rem"></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista" id="ing_pie_lineas">Todavía no agregaste ningún producto.</div>

      <!-- ============================================================
           TOTALES
           ============================================================ -->
      <div class="row g-3 mt-3">
        <div class="col-md-4">
          <div class="kpi">
            <small>VALOR DEL INGRESO (<span id="ing_moneda_txt">—</span>)</small>
            <div class="total-grande" id="ing_k_total">0</div>
          </div>
        </div>
        <div class="col-md-4">
          <div class="kpi"><small>Líneas</small><b id="ing_k_lineas">0</b></div>
          <div class="kpi mt-2"><small>Unidades</small><b id="ing_k_unidades">0</b></div>
        </div>
        <div class="col-md-4">
          <div class="pista">
            Al guardar, esto <b>entra al stock</b> con estos costos y actualiza el costo promedio
            de cada producto. Si algo no puede entrar, no entra nada.
            <br><br>
            Esto <b>no</b> crea la deuda con el proveedor. La factura se carga aparte, en
            <b>Facturas de Proveedor</b>, y ahí este ingreso va a aparecer en
            «Traer de una recepción».
          </div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="ing_btn_anular"  style="display:none">Anular</button>
      <button type="button" class="btn btn-success btn-lg" id="ing_btn_guardar">INGRESAR AL STOCK</button>
    </div>
    </form>
  </div>
</div>
</div>
