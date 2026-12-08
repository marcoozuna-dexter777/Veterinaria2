<?php
/* Fragmento: lo incluye vistas/timbrados/index.php. Pedido directo por URL no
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

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modaltimb .req::after { content:" *"; color:#dc2626; }
  #modaltimb .muestra {
    font-family: ui-monospace, monospace; font-size:1.3rem; letter-spacing:.06em;
    background:#f8fafc; border:1px solid #e2e8f0; border-radius:.4rem;
    padding:.6rem .9rem; text-align:center;
  }
</style>

<div id="modaltimb" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-lg m-auto">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title" id="timb_titulo">Cargar timbrado</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="timb_form" autocomplete="off">
    <div class="modal-body">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="timb_codigo" value=""/>

      <div id="timb_aviso" class="alert small" style="display:none"></div>

      <div class="row g-3">
        <div class="col-md-6">
          <label class="form-label req" for="timb_tipo">Para qué comprobante</label>
          <select class="form-select" id="timb_tipo">
            <option value="NOTA_CREDITO">Nota de crédito</option>
            <option value="NOTA_DEBITO">Nota de débito</option>
            <option value="NOTA_REMISION">Nota de remisión</option>
            <option value="FACTURA">Factura</option>
          </select>
          <div class="pista">Cada comprobante lleva su propia numeración.</div>
        </div>

        <div class="col-md-6">
          <label class="form-label req" for="timb_numero">Número de timbrado</label>
          <input type="text" class="form-control" id="timb_numero" maxlength="20"
                 placeholder="12345678">
          <div class="pista">El que da la SET.</div>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="timb_est">Establecimiento</label>
          <input type="text" class="form-control" id="timb_est" maxlength="3" value="001">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="timb_pto">Punto de expedición</label>
          <input type="text" class="form-control" id="timb_pto" maxlength="3" value="001">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="timb_desde">Desde el número</label>
          <input type="number" class="form-control" id="timb_desde" min="1" value="1">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="timb_hasta">Hasta el número</label>
          <input type="number" class="form-control" id="timb_hasta" min="1"
                 placeholder="sin tope">
          <div class="pista">Vacío = sin tope autorizado.</div>
        </div>

        <div class="col-md-4">
          <label class="form-label" for="timb_proximo">Próximo número a usar</label>
          <input type="number" class="form-control" id="timb_proximo" min="1">
          <div class="pista">Vacío = el primero del rango.</div>
        </div>
        <div class="col-md-4">
          <label class="form-label req" for="timb_vdesde">Vale desde</label>
          <input type="date" class="form-control" id="timb_vdesde">
        </div>
        <div class="col-md-4">
          <label class="form-label" for="timb_vhasta">Vale hasta</label>
          <input type="date" class="form-control" id="timb_vhasta">
          <div class="pista">Vacío = sin vencimiento.</div>
        </div>

        <div class="col-12">
          <label class="form-label">Así va a salir impreso</label>
          <div class="muestra" id="timb_muestra">001-001-0000001</div>
        </div>

        <div class="col-md-4">
          <div class="form-check mt-2">
            <input class="form-check-input" type="checkbox" id="timb_activo" checked>
            <label class="form-check-label" for="timb_activo">Activo</label>
          </div>
          <div class="pista">Solo puede haber uno activo por comprobante y punto.</div>
        </div>
        <div class="col-md-8">
          <label class="form-label" for="timb_observacion">Observación</label>
          <input type="text" class="form-control" id="timb_observacion" maxlength="255">
        </div>
      </div>

      <div class="pista mt-3">
        El próximo número <b>no se puede retroceder</b>, y si ya se emitió con este timbrado tampoco se
        puede cambiar el número inicial del rango.
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-success" id="timb_btn_guardar">Guardar</button>
    </div>
    </form>
  </div>
</div>
</div>
