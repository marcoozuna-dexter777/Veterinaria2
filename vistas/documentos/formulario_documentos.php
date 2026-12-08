<?php
/* Fragmento: lo incluye vistas/documentos/index.php. Pedido directo por URL
   no tiene conexion.php cargado y moriria con un fatal que XAMPP imprime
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
  #modaldoc .req::after { content:" *"; color:#dc2626; }
  #doc_masc_resultados { z-index:6; width:100%; max-height:22rem; overflow:auto; }
  #modaldoc table td, #modaldoc table th { font-size:.85rem; vertical-align:middle; }

  /* La ficha de la mascota, arriba: es lo que va impreso y hay que poder
     revisarlo de un vistazo antes de firmar. */
  .ficha { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.8rem 1rem; }
  .ficha .dato { display:inline-block; margin-right:1.4rem; }
  .ficha .dato small { display:block; color:#6b7280; font-size:.72rem; }
</style>

<div id="modaldoc" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="doc_titulo">Emitir documento</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="doc_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

      <div id="doc_aviso" class="alert small" style="display:none"></div>

      <div class="row g-3 mb-3">
        <div class="col-md-3">
          <label class="form-label req" for="doc_tipo">Qué se emite</label>
          <select class="form-select" id="doc_tipo">
            <option value="RECETA">Receta</option>
            <option value="CERT_VACUNACION">Certificado de vacunación</option>
            <option value="CERT_SALUD">Certificado de salud (viaje)</option>
            <option value="CONSTANCIA">Constancia</option>
          </select>
        </div>

        <div class="col-md-5 position-relative">
          <label class="form-label req" for="doc_masc_buscar">Mascota</label>
          <input type="text" class="form-control" id="doc_masc_buscar"
                 placeholder="Nombre de la mascota, del dueño, documento, teléfono o microchip…">
          <div id="doc_masc_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="doc_codmasc" value=""/>
        </div>

        <div class="col-md-2">
          <label class="form-label" for="doc_fecha">Fecha</label>
          <input type="date" class="form-control" id="doc_fecha">
        </div>

        <div class="col-md-2">
          <label class="form-label" for="doc_vet">Veterinario</label>
          <select class="form-select" id="doc_vet"><option value="">—</option></select>
        </div>
      </div>

      <div class="ficha mb-3" id="doc_ficha" style="display:none"></div>

      <div class="row g-3">
        <div class="col-md-5">
          <label class="form-label" for="doc_atencion">Sale de la consulta</label>
          <select class="form-select" id="doc_atencion"><option value="">Ninguna en particular</option></select>
          <div class="pista">Opcional. Sirve para que el papel quede atado a la atención.</div>
        </div>

        <div class="col-md-4">
          <label class="form-label" for="doc_diagnostico">Diagnóstico</label>
          <input type="text" class="form-control" id="doc_diagnostico" maxlength="500">
        </div>

        <div class="col-md-3" id="doc_bloque_vigencia">
          <label class="form-label" for="doc_vigencia">Válido hasta</label>
          <input type="date" class="form-control" id="doc_vigencia">
          <div class="pista">Los certificados de salud vencen.</div>
        </div>
      </div>

      <hr>

      <!-- ============================================================
           LO QUE SE RECETA

           La descripcion es texto libre y el producto es opcional: se
           receta lo que hace falta, venda o no la veterinaria.
           ============================================================ -->
      <div id="doc_bloque_receta">
        <div class="d-flex align-items-center mb-2">
          <h6 class="mb-0">Lo que se receta</h6>
          <button type="button" class="btn btn-sm btn-soft-primary ms-auto" id="doc_btn_linea">
            + agregar medicamento
          </button>
        </div>

        <div class="table-responsive">
          <table class="table table-sm" id="tabla_doc_lineas">
            <thead class="table-light">
              <tr>
                <th style="min-width:14rem">Medicamento</th>
                <th style="width:9rem">Dosis</th>
                <th style="width:10rem">Cada cuánto</th>
                <th style="width:9rem">Por cuánto tiempo</th>
                <th>Indicaciones</th>
                <th style="width:3rem"></th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista" id="doc_pie_lineas">Todavía no cargaste nada.</div>
        <hr>
      </div>

      <!-- Lo que tiene aplicado, para el certificado de vacunacion -->
      <div id="doc_bloque_vacunas" style="display:none">
        <h6 class="mb-2">Lo que va a salir impreso en el certificado</h6>
        <div class="table-responsive">
          <table class="table table-sm" id="tabla_doc_vacunas">
            <thead class="table-light">
              <tr><th>Qué</th><th>Clase</th><th>Fecha</th><th>Dosis</th><th>Próxima</th><th>Lote</th></tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista" id="doc_pie_vacunas"></div>
        <hr>
      </div>

      <div class="row g-3">
        <div class="col-md-8">
          <label class="form-label" for="doc_cuerpo">Texto del documento</label>
          <textarea class="form-control" id="doc_cuerpo" maxlength="4000" style="min-height:8rem"></textarea>
          <div class="pista">
            Es lo que se imprime tal cual. Se propone un texto según el tipo; corregilo si hace falta.
          </div>
        </div>
        <div class="col-md-4">
          <label class="form-label" for="doc_observacion">Observación interna</label>
          <textarea class="form-control" id="doc_observacion" maxlength="500" style="min-height:8rem"></textarea>
          <div class="pista">No se imprime.</div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-success btn-lg" id="doc_btn_guardar">Emitir e imprimir</button>
    </div>
    </form>
  </div>
</div>
</div>
