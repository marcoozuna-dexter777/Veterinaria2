/* =====================================================================
   VOLVER UN COMBO A SU VALOR POR DEFECTO

   Las pantallas, al apretar "Nuevo", limpiaban el formulario con
   $('#codesta').val(''), que deja el combo en "Seleccione un estado" aun
   cuando la respuesta es obvia: un almacen nuevo esta Activo.

   Esto NO adivina cual es el defecto: lo lee del <option data-defecto="1">
   que escribe opciones() en modelos/Catalogos.php, y ese sale de la
   columna por_defecto de dbo.Estados_Tabla. Un solo lugar donde decidirlo.

   Si el combo no tiene ninguna opcion marcada -cualquier otro catalogo-
   se comporta igual que antes y lo deja vacio.
   ===================================================================== */
function estadoPorDefecto(selector) {
    var combos = document.querySelectorAll(selector);
    for (var i = 0; i < combos.length; i++) {
        var c = combos[i];
        if (!c || c.tagName !== 'SELECT') { continue; }
        var d = c.querySelector('option[data-defecto="1"]');
        c.value = d ? d.value : '';
    }
}
