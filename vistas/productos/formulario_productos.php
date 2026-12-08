<?php
/* =========================================================================
   Fragmento: lo incluye vistas/productos/index.php dentro de su <body>.

   ARRIBA DE ESTE ARCHIVO HABIA TRES <link> Y UN <script> SUELTOS -las
   fuentes de Google, los Material Symbols y el CDN de Tailwind-, mas un
   <script id="tailwind-config"> enterrado a 50 lineas de distancia, en medio
   del formulario. Todo eso ya esta en el <head> de index.php, que es donde
   corresponde: un <link> escrito en medio del <body> igual funciona, pero
   llega cuando el navegador ya empezo a pintar y lo obliga a rehacer el
   calculo de estilos. Y la config de Tailwind cargada DESPUES del CDN no
   aplica a nada que ya se haya pintado.

   Tambien habia un <style type="text/tailwindcss"> con reglas para
   input:disabled sin prefijo de pantalla, que pintaba los campos
   deshabilitados de TODO el sistema, no solo los de este modal.
   ========================================================================= */
if (!isset($cat_prod)) { $cat_prod = new Catalogos(); }
?>
<!-- =========================================================================
     ESTILO DEL MODAL - el mismo que Unidades, Marcas, Almacenes y Tipos.

     TODO ESTA COLGADO DE #modalprod A PROPOSITO.

     QUINTA COPIA DE ESTE BLOQUE. Ya es hora de que se vaya a
     assets/css/compras.css bajo una clase propia -.modal-mant-, que los
     cinco index.php cargan. Mientras tanto, un cambio de color hay que
     hacerlo en cinco archivos.
     ========================================================================= -->
<style>
  /* El modal de productos es el unico ancho del grupo: tiene cuarenta y
     cinco campos en cinco secciones. Antes era 95vw x 95vh, que en un
     monitor grande dejaba los campos estirados a lo largo de toda la
     pantalla y la vista se perdia. */
  #modalprod .modal-dialog { max-width: 1100px; }
  #modalprod .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  /* ---- Encabezado ---- */
  #modalprod .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalprod .pr-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalprod .pr-icono .material-symbols-outlined { font-size: 20px; }
  #modalprod .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modalprod .pr-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  /* ---- La barra de secciones ----

     Son <a href="#seccion">, no pestanas: el formulario es una sola pagina
     larga y el enlace baja hasta la seccion. NO se convirtieron en pestanas
     de verdad porque funciones_productos.js no tiene el manejador que tienen
     los otros modulos -lo busque-, y unos botones que no hacen nada serian
     peor que un enlace que al menos te lleva. */
  #modalprod .pr-secciones { position: sticky; top: 0; z-index: 3;
      display: flex; gap: 1.25rem; flex-wrap: wrap;
      padding: 0 1.5rem; background: #fff;
      border-bottom: 1px solid #eaecf0; }
  #modalprod .pr-secciones a { display: inline-flex; align-items: center;
      padding: .875rem .125rem; font-size: .8125rem; font-weight: 500;
      color: #667085; text-decoration: none;
      border-bottom: 2px solid transparent; }
  #modalprod .pr-secciones a:hover { color: #405189; border-bottom-color: #c3cce4; }
  #modalprod .pr-secciones .material-symbols-outlined { font-size: 18px;
      margin-right: .375rem; }

  /* ---- Cuerpo ---- */
  #modalprod .modal-body { padding: 0; max-height: calc(100vh - 230px);
      overflow-y: auto; }
  #modalprod .pr-seccion { padding: 1.5rem; border-bottom: 1px solid #f2f4f7; }
  #modalprod .pr-seccion:last-child { border-bottom: 0; }
  #modalprod .pr-seccion > h3 { margin: 0 0 .125rem; font-size: 1rem;
      font-weight: 600; color: #101828; }
  #modalprod .pr-seccion > p.pr-bajada { margin: 0 0 1.125rem;
      font-size: .8125rem; color: #667085; }

  #modalprod .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalprod .form-control,
  #modalprod .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalprod textarea.form-control { height: auto; padding: .625rem .875rem; }
  #modalprod .form-control:focus,
  #modalprod .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modalprod .form-control:disabled,
  #modalprod .form-control[readonly] { background-color: #f2f4f7; color: #667085; }
  #modalprod .pr-req { color: #b42318; }
  #modalprod .pr-ruta-nivel { margin: 0 0 .5rem; padding: .4rem .625rem;
      font-size: .8125rem; color: #344054; background: #eef1f8;
      border-radius: 6px; }
  #modalprod .pr-ruta-nivel b { font-weight: 600; }
  #modalprod .pr-ayuda { display: block; margin-top: .3rem; font-size: .72rem;
      color: #667085; }

  /* El campo que bloquea el envio se marca en rojo. Sin esto, un required
     vacio que quedo fuera de la parte visible del modal hace que el boton
     Guardar "no haga nada", sin ningun cartel. */
  #modalprod .form-control.pr-mal,
  #modalprod .form-select.pr-mal { border-color: #b42318;
      box-shadow: 0 0 0 4px #fee4e2; }

  #modalprod .form-check-input { width: 1.125rem; height: 1.125rem;
      margin-top: .0625rem; border-color: #d0d5dd; }
  #modalprod .form-check-input:checked { background-color: #405189;
      border-color: #405189; }
  #modalprod .form-check-label { font-size: .875rem; color: #344054;
      padding-left: .25rem; }

  /* El arbol de niveles */
  #modalprod #miArbol { border: 1px solid #d0d5dd; border-radius: 8px;
      background: #f9fafb; padding: .75rem; max-height: 320px;
      overflow: auto; }
  #modalprod .jstree-default .jstree-clicked { background: transparent;
      box-shadow: none; }

  /* ---- El pie ---- */
  #modalprod .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalprod .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalprod .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modalprod .pr-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<div id="modalprod" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo">
  <div class="modal-dialog modal-dialog-centered">
    <div class="modal-content">

      <div class="modal-header">
        <span class="pr-icono" aria-hidden="true">
          <span class="material-symbols-outlined">inventory_2</span>
        </span>
        <div class="flex-grow-1" style="min-width:0">
          <h5 class="modal-title" id="lbltitulo"></h5>
          <p class="pr-ruta">Mantenimiento · Productos</p>
        </div>
        <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>

      <form method="post" id="prod_form">

        <!-- =================================================================
             LOS DOS HIDDEN DE USUARIO SE FUERON. Esto es lo que arreglo el
             "guardar no hace nada".

             Eran codususe y codusu, y llevaban el id del usuario desde el
             formulario hasta el procedimiento. Dos problemas:

             1) Un campo del formulario se edita desde el navegador:
                cualquiera podia guardar un producto a nombre de otro.

             2) El manejador de #btnnuevo en funciones_productos.js blanquea
                TODOS los hidden menos el csrf (linea 217), asi que los dos
                llegaban VACIOS. GuardarActualizarProducto hace
                "WHERE u.codusu = @UsuarioID" para ver los permisos: sin
                filas, @PuedeGuardar queda en NULL y no en cero. Como
                NULL = 0 y NULL = 1 son los dos UNKNOWN en SQL Server, no
                saltaba el RAISERROR de "no tenes permiso" NI se ejecutaba el
                INSERT. El alta contestaba "ok", no guardaba nada, y no
                dejaba rastro ni en el log de Apache.

             Ahora el usuario lo pone controladores/productos.php desde
             $_SESSION, que es de donde siempre tuvo que salir. Mismo arreglo
             que ya tenian Unidades, Marcas, Almacenes y Tipos de Producto.

             NO LOS REPONGAS. Si vuelven, vuelve el bug.
             =================================================================

             De paso se arregla la auditoria: el id "codusu" estaba DOS veces
             en la pagina -el hidden y el campo "Creado por"-, y
             funciones_productos.js hace $('#codusu').val(data.codusu) en la
             linea 817. jQuery agarraba el primero, o sea el hidden, asi que
             "Creado por" nunca se llenaba. Ahora el id es unico y el campo
             se llena solo.
             =================================================================

             ================================================================= -->

        <!-- El token anti-CSRF. Lo habia perdido en el cambio de diseno.

             Hoy controladores/productos.php NO lo valida -es de los modulos
             que todavia no se migraron-, asi que no rompia nada, pero
             funciones_productos.js lo tiene en cuenta cuando limpia el
             formulario (linea 218, .not('[name=csrf]')), y el dia que se
             migre el controlador tiene que estar. -->
        <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>


        <!-- El par nivel + codigo que escribe el arbol de Niveles
             Mercadologicos. Es UNO solo: el producto se clasifica en un nodo,
             no en varios. -->
        <input type="hidden" name="nivel" id="nivel" value=""/>
        <input type="hidden" name="codigo" id="codigo" value=""/>

        <nav class="pr-secciones">
          <a href="#informacion-general"><span class="material-symbols-outlined">description</span>Información General</a>
          <a href="#clasificacion-atributos"><span class="material-symbols-outlined">category</span>Clasificación y Atributos</a>
          <a href="#precios-stock"><span class="material-symbols-outlined">inventory</span>Costos y Stock</a>
          <a href="#logistica-dimensiones"><span class="material-symbols-outlined">local_shipping</span>Logística y Dimensiones</a>
          <a href="#auditoria"><span class="material-symbols-outlined">history</span>Auditoría</a>
        </nav>

        <div class="modal-body">

          <!-- ============================================================= -->
          <div class="pr-seccion" id="informacion-general">
            <h3>Información General</h3>
            <p class="pr-bajada">Datos básicos y de identificación del producto.</p>

            <!-- EL CODIGO VA OCULTO, Y VA FUERA DE LA FILA.

                 Lo pone la base sola y nadie busca por numero: se busca por
                 nombre. Visible solo ocupaba una columna con una caja gris
                 que en un alta decia "(nuevo)".

                 Estaba adentro del .row. Un hidden no se ve, pero Bootstrap
                 le aplica igual el padding del gutter y el margin-top de
                 .gy-3 a TODO hijo directo de .row, asi que metia un
                 desplazamiento que no era de nadie. Afuera no molesta.

                 PERO EL CAMPO SIGUE EXISTIENDO. Es el valor que le dice al
                 controlador si esto es un alta o una edicion, y el js del
                 modulo lo lee y lo escribe. Un hidden viaja en el POST igual
                 que un readonly; el que NO viaja es un disabled.
                 No lo vuelvas a poner visible. -->
            <input type="hidden" id="codigo_producto" name="codigo_producto"/>

            <div class="row gy-3">

              <div class="col-md-8">
                <label class="form-label" for="nombre">Nombre <span class="pr-req">*</span></label>
                <input type="text" class="form-control" id="nombre" name="nombre" required/>
              </div>

              <div class="col-md-2">
                <label class="form-label" for="sku">SKU</label>
                <input type="text" class="form-control" id="sku" name="sku" readonly/>
              </div>

              <div class="col-md-2">
                <label class="form-label" for="codesta">Estado <span class="pr-req">*</span></label>
                <!-- El placeholder va SIN selected.

                     Con selected, si por lo que sea no hay un estado marcado
                     como por defecto, el combo abre en "Seleccione estado",
                     que vale "" y no pasa el required. Sin selected, el
                     navegador elige solo la primera opcion habilitada, o sea
                     el primer estado real. El disabled queda para que no se
                     pueda volver al placeholder a mano. -->
                <select class="form-select" id="codesta" name="codesta" required>
                  <option disabled value="">Seleccione estado</option>
                  <?php
                    /* ANTES: este bloque abria una SEGUNDA conexion a la base desde
                       la vista -con usuario y contrasena- y listaba los CUARENTA
                       estados de dbo.estados, incluidos "Enviado" y "En Transito".

                       Ahora sale de modelos/Catalogos.php, que reusa la conexion
                       que conexion.php ya dejo abierta, convierte el encoding y
                       pide SOLO los estados de productos: Activo, Inactivo y
                       Descontinuado. Ademas deja Activo elegido al dar de alta. */
                    opciones($cat_prod->estados('productos'));
                  ?>
                </select>
                <div class="invalid-feedback">Por favor seleccione un estado válido.</div>
              </div>

              <!-- type="number" en un codigo de barras estaba mal: un EAN-13
                   tiene trece digitos y no entra en el double de JavaScript
                   sin perder el ultimo; ademas los que empiezan con cero
                   perdian el cero, y la flechita del spinner sumaba uno al
                   rozar la rueda del mouse. inputmode="numeric" deja el
                   teclado numerico en el telefono sin convertirlo en numero. -->
              <div class="col-md-3">
                <label class="form-label" for="codigo_barras">Código de Barras</label>
                <input type="text" inputmode="numeric" class="form-control" id="codigo_barras" name="codigo_barras"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="codigo_externo">Código Externo</label>
                <input type="text" class="form-control" id="codigo_externo" name="codigo_externo"/>
              </div>

              <div class="col-md-6">
                <label class="form-label" for="descripcion_corta">Descripción Corta</label>
                <textarea class="form-control" id="descripcion_corta" name="descripcion_corta" rows="2"
                          placeholder="Añade una descripción breve"></textarea>
              </div>

              <div class="col-12">
                <label class="form-label" for="descripcion_larga">Descripción Larga</label>
                <textarea class="form-control" id="descripcion_larga" name="descripcion_larga" rows="4"
                          placeholder="Describe detalladamente el producto"></textarea>
              </div>

            </div>
          </div>

          <!-- ============================================================= -->
          <div class="pr-seccion" id="clasificacion-atributos">
            <h3>Clasificación y Atributos</h3>
            <p class="pr-bajada">Categorización, marca y características específicas del producto.</p>

            <div class="row gy-3">

              <div class="col-md-3">
                <label class="form-label" for="codigo_marca">Marca <span class="pr-req">*</span></label>
                <select class="form-select" id="codigo_marca" name="codigo_marca" required>
                  <option selected disabled value="">Seleccione la Marca</option>
                  <?php
                    /* ANTES: conexion propia con sqlsrv_connect(), "SELECT
                       codigo_marca, nombre_marca FROM marca" a mano, y al final
                       sqlsrv_close($conn) -que cerraba la conexion COMPARTIDA de
                       la pagina-. Habia cuatro bloques asi en este archivo. */
                    opciones($cat_prod->marcas());
                  ?>
                </select>
                <div class="invalid-feedback">Por favor seleccione una marca válida.</div>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="codtip">Tipo de Producto <span class="pr-req">*</span></label>
                <select class="form-select" id="codtip" name="codtip" required>
                  <option selected disabled value="">Seleccione el tipo de Producto</option>
                  <?php opciones($cat_prod->tipos_producto()); ?>
                </select>
                <div class="invalid-feedback">Por favor seleccione un tipo válido.</div>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="modelo">Modelo</label>
                <input type="text" class="form-control" id="modelo" name="modelo"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="color">Color</label>
                <input type="text" class="form-control" id="color" name="color"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="talla">Talla</label>
                <input type="text" class="form-control" id="talla" name="talla"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="temporada">Temporada</label>
                <input type="text" class="form-control" id="temporada" name="temporada"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="pais_origen">País de Origen</label>
                <input type="text" class="form-control" id="pais_origen" name="pais_origen"/>
              </div>

              <div class="col-12">
                <label class="form-label">Niveles Mercadológicos</label>

                <!-- Donde esta clasificado hoy, en texto.

                     Antes esto se "mostraba" abriendo las ramas hasta el
                     nodo, y al editar un producto el arbol aparecia con
                     cuatro o cinco niveles desplegados. Ahora el arbol queda
                     plegado y la ruta se lee aca, que ademas se entiende de
                     un vistazo sin tener que recorrer el arbol con la vista. -->
                <p id="nivel_actual" class="pr-ruta-nivel" style="display:none"></p>

                <div id="miArbol"></div>
                <span class="d-block mt-2" style="font-size:.75rem;color:#667085">
                  Tildá el nodo donde va el producto. Es uno solo: si tildás otro, se reemplaza.
                </span>
              </div>

            </div>
          </div>

          <!-- ============================================================= -->
          <div class="pr-seccion" id="precios-stock">
            <h3>Costos y Stock</h3>
            <p class="pr-bajada">Información financiera y de inventario.</p>

            <div class="row gy-3">

              <!-- LOS DOS COSTOS SON DE SOLO LECTURA.

                   No se cargan a mano: salen de las compras. El costo
                   promedio lo recalcula el sistema con cada recepcion, y el
                   estandar es el ultimo costo de compra. Escribirlos aca
                   crearia una segunda verdad que no coincide con lo que
                   realmente entro al deposito, y el asiento de costo de la
                   venta saldria por un valor que nadie puede justificar.

                   readonly y NO disabled: un campo disabled no viaja en el
                   POST, y el controlador espera los dos parametros. Con
                   readonly el valor sigue yendo, que es lo que hace que una
                   edicion no los borre. -->
              <div class="col-md-3">
                <label class="form-label" for="costo_estandar">Costo Estándar</label>
                <input type="number" class="form-control" id="costo_estandar" name="costo_estandar" readonly tabindex="-1"/>
                <span class="pr-ayuda">Lo trae la última compra.</span>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="costo_promedio">Costo Promedio</label>
                <input type="number" class="form-control" id="costo_promedio" name="costo_promedio" readonly tabindex="-1"/>
                <span class="pr-ayuda">Lo recalcula cada recepción.</span>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="margen_objetivo">Margen Objetivo (%)</label>
                <input type="number" class="form-control" id="margen_objetivo" name="margen_objetivo" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="punto_reorden">Punto de Reorden</label>
                <input type="number" class="form-control" id="punto_reorden" name="punto_reorden" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="metodo_valuacion">Método de Valoración <span class="pr-req">*</span></label>
                <select class="form-select" id="metodo_valuacion" name="metodo_valuacion" required>
                  <option selected disabled value="">Seleccione el Método</option>
                  <option>FIFO</option>
                  <option>LIFO</option>
                  <option>Promedio Ponderado</option>
                </select>
                <div class="invalid-feedback">Por favor seleccione un Método válido.</div>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="codigo_impuesto">Tipo de Impuesto <span class="pr-req">*</span></label>
                <select class="form-select" id="codigo_impuesto" name="codigo_impuesto" required>
                  <option selected disabled value="">Seleccione el Impuesto</option>
                  <?php opciones($cat_prod->impuestos()); ?>
                </select>
                <div class="invalid-feedback">Por favor seleccione un impuesto válido.</div>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="stock_minimo">Stock Mínimo</label>
                <input type="number" class="form-control" id="stock_minimo" name="stock_minimo" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="stock_maximo">Stock Máximo</label>
                <input type="number" class="form-control" id="stock_maximo" name="stock_maximo" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="lead_time_dias">Lead Time Días</label>
                <input type="number" class="form-control" id="lead_time_dias" name="lead_time_dias" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <!-- Las cuatro banderas.

                   Venian las cuatro con checked escrito en el HTML. Eso decia
                   que todo producto nuevo requiere lote, serie Y caducidad, que
                   para un collar no tiene sentido. Ademas chocaba con lo que
                   hizo tipos_y_banderas.sql, que puso las columnas en NOT NULL
                   con DEFAULT 0: el formulario proponia 1 y la base 0.

                   Queda tildado solo "Gestionar stock", que si es lo normal. -->
              <div class="col-12">
                <div class="row gy-2 pt-2">
                  <div class="col-md-3">
                    <div class="form-check">
                      <input class="form-check-input" type="checkbox" id="gestiona_stock" name="gestiona_stock" checked/>
                      <label class="form-check-label" for="gestiona_stock">Gestionar stock</label>
                    </div>
                  </div>
                  <div class="col-md-3">
                    <div class="form-check">
                      <input class="form-check-input" type="checkbox" id="requiere_lote" name="requiere_lote"/>
                      <label class="form-check-label" for="requiere_lote">Requiere Lote</label>
                    </div>
                  </div>
                  <div class="col-md-3">
                    <div class="form-check">
                      <input class="form-check-input" type="checkbox" id="requiere_serie" name="requiere_serie"/>
                      <label class="form-check-label" for="requiere_serie">Requiere Serie</label>
                    </div>
                  </div>
                  <div class="col-md-3">
                    <div class="form-check">
                      <input class="form-check-input" type="checkbox" id="requiere_caducidad" name="requiere_caducidad"/>
                      <label class="form-check-label" for="requiere_caducidad">Requiere Caducidad</label>
                    </div>
                  </div>
                </div>
              </div>

            </div>
          </div>

          <!-- ============================================================= -->
          <div class="pr-seccion" id="logistica-dimensiones">
            <h3>Logística y Dimensiones</h3>
            <p class="pr-bajada">Datos para envío, almacenamiento y manejo del producto.</p>

            <div class="row gy-3">

              <div class="col-md-3">
                <label class="form-label" for="codigo_unidad">Unidad de Medida <span class="pr-req">*</span></label>
                <select class="form-select" id="codigo_unidad" name="codigo_unidad" required>
                  <option selected disabled value="">Seleccione una Unidad</option>
                  <?php opciones($cat_prod->unidades()); ?>
                </select>
                <div class="invalid-feedback">Por favor seleccione una unidad válida.</div>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="peso_neto_kg">Peso Neto (kg)</label>
                <input type="number" class="form-control" id="peso_neto_kg" name="peso_neto_kg" min="0" step="0.01" placeholder="0.00"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="peso_bruto_kg">Peso Bruto (kg)</label>
                <input type="number" class="form-control" id="peso_bruto_kg" name="peso_bruto_kg" min="0" step="0.01" placeholder="0.00"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="largo_cm">Largo (cm)</label>
                <input type="number" class="form-control" id="largo_cm" name="largo_cm" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="ancho_cm">Ancho (cm)</label>
                <input type="number" class="form-control" id="ancho_cm" name="ancho_cm" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="alto_cm">Alto (cm)</label>
                <input type="number" class="form-control" id="alto_cm" name="alto_cm" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="unidad_contenido">Unidad Contenido</label>
                <input type="number" class="form-control" id="unidad_contenido" name="unidad_contenido" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="contenido_neto">Contenido Neto</label>
                <input type="number" class="form-control" id="contenido_neto" name="contenido_neto" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="unidades_por_caja">Unidades por Caja</label>
                <input type="number" class="form-control" id="unidades_por_caja" name="unidades_por_caja" min="0" step="0.1" placeholder="0.0"/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="cajas_por_pallet">Cajas por Pallet</label>
                <input type="number" class="form-control" id="cajas_por_pallet" name="cajas_por_pallet" min="0" step="0.1" placeholder="0.0"/>
              </div>

            </div>
          </div>

          <!-- ============================================================= -->
          <div class="pr-seccion" id="auditoria">
            <h3>Auditoría</h3>
            <p class="pr-bajada">Historial de creación y modificaciones del producto.</p>

            <div class="row gy-3">

              <div class="col-md-3">
                <label class="form-label" for="fecha_alta">Fecha de Alta</label>
                <input type="text" class="form-control" id="fecha_alta" name="fecha_alta" disabled/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="fecha_modificacion">Última Modificación</label>
                <input type="text" class="form-control" id="fecha_modificacion" name="fecha_modificacion" disabled/>
              </div>

              <!-- Ya no lleva name=: es de solo lectura y lo llena el
                   servidor, asi que no tiene por que viajar en el POST. Y el
                   id ahora es unico en la pagina -el hidden que lo repetia se
                   fue-, asi que funciones_productos.js por fin lo encuentra y
                   "Creado por" se llena. -->
              <div class="col-md-3">
                <label class="form-label" for="codusu">Creado por</label>
                <input type="text" class="form-control" id="codusu" disabled/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="usuario_modificacion">Modificado por</label>
                <input type="text" class="form-control" id="usuario_modificacion" name="usuario_modificacion" disabled/>
              </div>

              <div class="col-md-3">
                <label class="form-label" for="fecha_baja">Fecha de Baja</label>
                <input type="text" class="form-control" id="fecha_baja" name="fecha_baja" disabled/>
              </div>

            </div>
          </div>

        </div><!-- /modal-body -->

        <!-- =================================================================
             PIE

             DAR DE BAJA VA ACA, NO EN LA GRILLA.

             La grilla tenia una columna con el tacho de eliminar. Se fue, junto
             con la del lapiz, y la baja quedo donde esta en el resto del
             sistema -Clientes, Mascotas, Empleados, Usuarios, Roles-: en el pie
             del modal, a la IZQUIERDA y separada de Guardar por todo el ancho.
             Son acciones de distinto peso y una al lado de la otra invita al
             clic equivocado.

             type="button" a proposito: adentro de un <form>, un boton sin type
             es submit, y daria de baja al apretar Enter en cualquier campo.

             LA CLASE d-none NO SE TOCA: funciones_productos.js hace
             $('#btnbaja').removeClass('d-none') en la linea 921 para mostrarlo
             al editar, y addClass('d-none') en la 236 al dar de alta. Si
             arranca sin esa clase, se ve el boton de baja en un alta.
             ================================================================= -->
        <div class="modal-footer">
          <button type="button" id="btnbaja" class="d-none btn btn-danger">Dar de baja</button>

          <p class="pr-obligatorio"><span class="pr-req">*</span> Campo obligatorio</p>

          <button type="button" id="btncancelar" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
          <button type="submit" id="btnguardar" class="btn btn-primary">Guardar Cambios</button>
        </div>

      </form>
    </div><!-- /modal-content -->
  </div><!-- /modal-dialog -->
</div><!-- /modalprod -->

<script>
/* ===========================================================================
   POR QUE GUARDAR "NO HACIA NADA"

   El formulario tiene seis campos required. Si alguno queda vacio, el
   navegador cancela el envio ANTES de disparar el evento submit: el
   manejador de funciones_productos.js nunca corre, no sale ninguna peticion,
   y por lo tanto tampoco hay nada en el log del servidor. Desde afuera
   parece que el boton esta roto.

   Normalmente el navegador muestra un globito sobre el campo culpable, pero
   este modal tiene su propio scroll: si el campo quedo fuera de la parte
   visible, el globito se dibuja donde no se ve y el usuario no se entera.

   El evento 'invalid' SI se dispara, uno por cada campo que falla. Se
   escucha en captura -el tercer argumento en true- porque 'invalid' no
   burbujea.
   =========================================================================== */
/* ===========================================================================
   DEVOLVER LOS VALORES POR DEFECTO DESPUES DE "NUEVO"

   ESTE ES EL ARREGLO DEL "GUARDAR NO HACE NADA".

   El manejador de #btnnuevo en funciones_productos.js (linea 219) hace:

       $('#prod_form').find('select').val('');

   Un barrido sobre TODOS los combos. Se lleva puesto el estado que el
   servidor dejo elegido -el <option selected> que pone opciones() con el
   por_defecto de Estados_Tabla- y deja el combo en el placeholder, que vale
   "" y no pasa el required.

   A partir de ahi, apretar Guardar no hacia nada: el navegador cancelaba el
   envio, no salia ninguna peticion, y por eso tampoco habia nada en el log
   del servidor ni en la base. Tres sintomas, una sola causa.

   Se arregla aca y no en funciones_productos.js a proposito: esa linea
   tambien limpia los otros catorce combos, que SI tienen que quedar vacios
   en un alta. Lo unico que hay que devolver es lo que tiene un valor
   natural. Se usa shown.bs.modal porque corre DESPUES del manejador de
   #btnnuevo; con show.bs.modal el barrido lo pisaria de nuevo.
   =========================================================================== */
$(document).on('shown.bs.modal', '#modalprod', function () {

    /* Solo en un alta. En una edicion, editar() ya puso los valores del
       producto y no hay que tocarlos. */
    if ($('#codigo_producto').val()) { return; }

    var $e = $('#codesta');

    /* Primero el marcado como por defecto -lo escribe opciones() con
       data-defecto-, y si no hay ninguno, el primer estado real. */
    var $def = $e.find('option[data-defecto="1"]').first();
    if (!$def.length) {
        $def = $e.find('option').filter(function () {
            return this.value !== '' && !this.disabled;
        }).first();
    }
    if ($def.length) { $e.val($def.val()); }

    /* Gestionar stock vuelve tildado: el barrido de #btnnuevo destilda todo,
       y un producto que no mueve stock es la excepcion, no la regla. */
    $('#gestiona_stock').prop('checked', true);
});

(function () {
  var form = document.getElementById('prod_form');
  if (!form) { return; }

  var primero = null;

  form.addEventListener('invalid', function (e) {
    var campo = e.target;
    campo.classList.add('pr-mal');
    if (!primero) { primero = campo; }
  }, true);

  form.addEventListener('submit', function () { primero = null; }, true);

  /* El globito nativo se cancela y se reemplaza por algo que si se ve: la
     seccion se abre, el campo se centra en el scroll del modal y toma el
     foco. Va en setTimeout(0) para que corra despues de que el navegador
     termine de recorrer todos los campos y 'primero' sea de verdad el
     primero. */
  form.addEventListener('invalid', function () {
    setTimeout(function () {
      if (!primero) { return; }
      primero.scrollIntoView({ block: 'center', behavior: 'smooth' });
      primero.focus({ preventScroll: true });

      var etiqueta = form.querySelector('label[for="' + primero.id + '"]');
      var nombre = etiqueta ? etiqueta.textContent.replace('*', '').trim()
                            : primero.name;

      if (window.Swal) {
        Swal.fire({
          icon: 'info',
          title: 'Falta completar un campo',
          text: '"' + nombre + '" es obligatorio.',
          confirmButtonColor: '#405189'
        });
      }
      primero = null;
    }, 0);
  }, true);

  /* La marca roja se va en cuanto el campo se arregla. */
  form.addEventListener('input',  limpiarMarca, true);
  form.addEventListener('change', limpiarMarca, true);
  function limpiarMarca(e) {
    if (e.target.checkValidity && e.target.checkValidity()) {
      e.target.classList.remove('pr-mal');
    }
  }
})();
</script>

<?php
/* =========================================================================
   EL ARBOL DE NIVELES MERCADOLOGICOS

   Lo que habia aca abajo abria su propia conexion con conexion_sqlsrv(), y al
   terminar hacia sqlsrv_close($conn). Esa es la conexion COMPARTIDA de la
   pagina: cerrarla deja sin base a todo lo que venga despues. Habia cuatro
   bloques asi en este archivo -marca, tipo de producto, impuesto y este-.

   Ademas hacia una consulta por familia, otra por cada categoria, otra por
   cada conjunto y otra por cada grupo. Con un catalogo real son cientos de
   idas y vueltas a la base para armar un arbol. Ahora son CINCO consultas en
   total -una por nivel- y el arbol se arma en memoria.
   ========================================================================= */
$conn = conexion_sqlsrv();
if ($conn === false) { die('No hay conexion a la base.'); }

$niveles = array(
    array('tabla' => 'familia',   'cod' => 'codfam', 'nom' => 'nomfam', 'padre' => null),
    array('tabla' => 'categoria', 'cod' => 'codcat', 'nom' => 'nomcat', 'padre' => 'codfam'),
    array('tabla' => 'conjunto',  'cod' => 'codcon', 'nom' => 'nomcon', 'padre' => 'codcat'),
    array('tabla' => 'grupo',     'cod' => 'codgru', 'nom' => 'nomgru', 'padre' => 'codcon'),
    array('tabla' => 'sub',       'cod' => 'codsub', 'nom' => 'nomsub', 'padre' => 'codgru'),
);

/* $plano queda indexado por el id unico del nodo. */
$plano = array();
$hijos_de = array();

foreach ($niveles as $n => $def) {
    $cols = $def['cod'] . ', ' . $def['nom'] . ($def['padre'] ? ', ' . $def['padre'] : '');
    $st = sqlsrv_query($conn, 'SELECT ' . $cols . ' FROM ' . $def['tabla']);
    if ($st === false) { continue; }

    while ($r = sqlsrv_fetch_array($st, SQLSRV_FETCH_ASSOC)) {
        /* EL ID TIENE QUE SER UNICO EN TODO EL ARBOL.

           Antes todas las familias tenian id "1", todas las categorias "2", y
           asi. jstree exige ids unicos; con repetidos descarta nodos en
           silencio, asi que de dos familias se veia una sola. Ahora el id es
           nivel + "-" + codigo, que no se puede repetir.

           El nivel -1 a 5- va aparte, en data.nivel, que es lo que el
           formulario guarda junto con el codigo. */
        $id = ($n + 1) . '-' . $r[$def['cod']];
        $padre = $def['padre'] ? ($n . '-' . $r[$def['padre']]) : '#';

        $plano[$id] = array(
            'id'     => $id,
            'text'   => mb_convert_encoding((string)$r[$def['nom']], 'UTF-8', 'Windows-1252'),
            'data'   => array('codigo' => $r[$def['cod']], 'nivel' => $n + 1),
            'parent' => $padre,
        );
        $hijos_de[$padre][] = $id;
    }
    sqlsrv_free_stmt($st);
}

/* NO se llama a sqlsrv_close(): la conexion es de la pagina, no de este
   bloque. La cierra PHP al terminar la peticion. */

/* jstree acepta la lista plana con 'parent'; no hace falta anidar a mano.
   Se descartan los nodos cuyo padre no existe -datos sueltos-, porque jstree
   corta el arbol entero si encuentra un parent que no esta. */
$arbol = array();
foreach ($plano as $id => $nodo) {
    if ($nodo['parent'] === '#' || isset($plano[$nodo['parent']])) {
        $arbol[] = $nodo;
    }
}
?>
<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/jstree/3.3.12/themes/default/style.min.css"/>
<script src="https://cdnjs.cloudflare.com/ajax/libs/jstree/3.3.12/jstree.min.js"></script>
<script>
(function () {
  var datosArbol = <?php echo json_encode($arbol, JSON_UNESCAPED_UNICODE); ?>;

  /* ===========================================================================
     POR QUE EL ARBOL NO DEJABA TILDAR NADA

     Habia DOS manejadores de clic delegados en document: uno sobre
     '#miArbol .jstree-anchor' para abrir y cerrar la rama, y otro sobre
     '#miArbol .jstree-checkbox' para tildar.

     El problema es que el checkbox esta ADENTRO del anchor. Un clic en el
     cuadradito hace match con los dos selectores, y como los dos manejadores
     cuelgan del MISMO elemento -document-, e.stopPropagation() no sirve para
     nada entre ellos: eso corta el burbujeo hacia arriba, no los otros
     manejadores del mismo nodo. Asi que tildar tambien abria o cerraba la
     rama, y entre el preventDefault y el toggle el tilde no quedaba nunca.

     Ahora no hay manejadores de clic propios. El plugin checkbox de jstree ya
     sabe hacer todo esto; lo unico que se le agrega es la regla de que haya un
     solo tildado, y eso se hace escuchando su evento, no peleandole al clic.
     =========================================================================== */

  var $a = $('#miArbol');
  var ajustando = false;   // evita la cascada de eventos al destildar

  function armar() {
    if (!$a.length || $a.data('armado')) { return; }

    $a.jstree({
      core: {
        data: datosArbol,
        themes: { dots: true, icons: true }
      },
      plugins: ['checkbox'],
      checkbox: {
        /* tie_selection en false separa "tildado" de "seleccionado": el
           tilde es el dato que se guarda, la seleccion es solo visual. */
        tie_selection: false,
        /* three_state y cascade apagados: tildar una familia NO tilda sus
           categorias. El producto va en UN nodo, no en una rama entera. */
        three_state: false,
        cascade: 'none',
        /* El tilde se pone en el cuadradito, no clickeando el nombre. */
        whole_node: false
      }
    });

    $a.data('armado', true);
  }

  /* Se arma al abrir el modal: antes el div no tiene tamanio y jstree
     calcula mal el alto. Si el modal ya se abrio una vez, no se rehace. */
  $(document).on('shown.bs.modal', '#modalprod', function () {
    var yaEstaba = $a.data('armado');
    armar();
    /* Si ya estaba armado, ready.jstree no se dispara: hay que acomodarlo
       a mano. Si se acaba de armar, lo hace ready y no se duplica. */
    if (yaEstaba) { acomodarArbol(); }
  });

  /* TOCAR EL NOMBRE ABRE Y CIERRA LA RAMA.

     De fabrica, jstree despliega SOLO con la flechita de la izquierda: un
     clic en el nombre nada mas selecciona. Con 241 nodos y cinco escalones,
     acertarle a una flecha de ocho pixeles para bajar cinco veces es
     insufrible.

     Se engancha a select_node y no a un manejador de clic propio. Es la
     diferencia con la version anterior, que no dejaba tildar: un clic en el
     cuadradito hacia match con el selector del nombre -el checkbox esta
     adentro del anchor- y los dos manejadores colgaban de document, donde
     stopPropagation() no corta nada entre ellos.

     Con tie_selection en false, el cuadradito NO selecciona: solo tilda. Asi
     que este evento se dispara unicamente cuando se toca el nombre, y las
     dos cosas dejan de pisarse.

     deselect_node despues del toggle: si no, el nodo queda con el fondo de
     "seleccionado" y se confunde con el tildado, que es el que de verdad
     clasifica. */
  $a.on('select_node.jstree', function (e, data) {
    data.instance.toggle_node(data.node);
    data.instance.deselect_node(data.node);
  });

  /* UN SOLO NODO TILDADO.

     El producto guarda un par nivel + codigo, uno solo. Al tildar uno se
     destildan los demas. La bandera 'ajustando' esta porque uncheck_node
     dispara su propio evento, y sin ella el uncheck de abajo borraria los
     campos que este mismo bloque acaba de llenar. */
  $a.on('check_node.jstree', function (e, data) {
    if (ajustando) { return; }

    var t = $a.jstree(true);
    var otros = t.get_checked(false).filter(function (id) { return id !== data.node.id; });

    if (otros.length) {
      ajustando = true;
      otros.forEach(function (id) { t.uncheck_node(id); });
      ajustando = false;
    }

    $('#codigo').val(data.node.data ? data.node.data.codigo : '');
    $('#nivel').val(data.node.data ? data.node.data.nivel : '');
    mostrarRuta();
  });

  $a.on('uncheck_node.jstree', function () {
    if (ajustando) { return; }
    $('#codigo').val('');
    $('#nivel').val('');
    mostrarRuta();
  });

  /* COMO TIENE QUE ESTAR EL ARBOL CADA VEZ QUE SE ABRE EL MODAL.

     El arbol se construye UNA sola vez y despues se reusa, asi que se queda
     tal cual lo dejo el usuario la vez anterior: con las ramas que abrio
     todavia abiertas. Al volver a entrar aparecian ocho o diez niveles
     desplegados de un producto que no tenia nada que ver.

     Entonces, en cada apertura:
       - se pliega todo y se destilda todo;
       - si es una EDICION, se abre solo el camino hasta el nodo donde esta
         clasificado el producto, y se lo deja tildado.

     La bandera 'ajustando' evita que el uncheck_all y el check_node de aca
     disparen los manejadores de mas arriba y terminen borrando #nivel y
     #codigo, que es justo lo que se esta por usar. */
  function acomodarArbol() {
    var t = $a.jstree(true);
    if (!t) { return; }

    var nivel = $('#nivel').val(), codigo = $('#codigo').val();

    ajustando = true;
    t.close_all();
    t.uncheck_all();
    t.deselect_all();

    if (nivel && codigo) {
      var id = nivel + '-' + codigo;
      if (t.get_node(id)) {
        /* Se tilda, pero NO se abre el camino hasta el.

           Abrirlo dejaba el arbol con cuatro o cinco ramas desplegadas cada
           vez que se editaba un producto. La ruta se muestra como texto
           arriba del arbol, que cumple la misma funcion -saber donde esta
           clasificado- sin desarmar la vista. */
        t.check_node(id);
      }
    }
    ajustando = false;
    mostrarRuta();
  }

  /* La ruta del nodo tildado, en texto. get_path la arma con los nombres de
     todos los padres, que es justo lo que hacia falta ver. */
  function mostrarRuta() {
    var $p = $('#nivel_actual');
    var t = $a.jstree(true);
    var nivel = $('#nivel').val(), codigo = $('#codigo').val();

    if (!t || !nivel || !codigo) { $p.hide().empty(); return; }

    var nodo = t.get_node(nivel + '-' + codigo);
    if (!nodo) { $p.hide().empty(); return; }

    $p.html('<b>Clasificado en:</b> ' + t.get_path(nodo, ' › ')).show();
  }

  /* Hacen falta los dos enganches. ready.jstree cubre la PRIMERA apertura,
     cuando el arbol todavia se esta dibujando y shown.bs.modal ya paso. El
     shown.bs.modal de abajo cubre todas las siguientes, cuando el arbol ya
     existe y ready no vuelve a dispararse. */
  $a.on('ready.jstree refresh.jstree', acomodarArbol);
})();
</script>
