/* =========================================================================
   AVISO DE SESION VENCIDA  -  VALE PARA TODAS LAS PANTALLAS

   El problema que resuelve, medido el 2026-11-01 en las 45 pantallas:

   - Los controladores contestan HTTP 401 con {"error":"Sesion expirada"}
     cuando la sesion no esta. Eso ya estaba bien hecho en 40 de 41.

   - Pero NINGUNA pantalla tenia un manejo de error de ajax: ni una sola
     tenia ajaxError. Y las grillas se inicializan con
     $.fn.dataTable.ext.errMode = 'none', que le dice a DataTables que no
     avise nada. Resultado: con la sesion vencida la grilla se queda en
     "Procesando..." para siempre y la pantalla no dice por que. El usuario
     cree que el sistema se colgo.

   Esto engancha un solo manejador en document y atiende cualquier llamada
   que vuelva con 401, venga de la grilla, de un guardado o de un combo.

   POR QUE UN SOLO CARTEL: una pantalla dispara varias llamadas al abrirse
   (la grilla, los combos, las notificaciones). Si la sesion vencio, TODAS
   vuelven 401. Sin la bandera saldrian cinco o seis carteles encimados.

   POR QUE NO alert(): un alert detiene el navegador hasta que alguien
   aprieta Aceptar, y con varias llamadas en curso eso es exactamente lo que
   hacia parecer que la pantalla se trababa (ver gen-03). Se usa Swal, que no
   bloquea, y si no estuviera cargado se arma un cartel propio.
   ========================================================================= */
(function () {

    if (typeof jQuery === 'undefined') { return; }

    /* El archivo puede quedar incluido dos veces en alguna pantalla -ya pasa
       con modulos.js en 26 de ellas-, asi que se protege solo. */
    if (window.__avisoSesionVencida) { return; }
    window.__avisoSesionVencida = true;

    var yaAviso = false;

    function volverAEntrar() {
        /* La pantalla de login esta en la raiz del proyecto. Se arma la ruta
           desde la ubicacion actual y no a mano, porque estas vistas estan a
           dos carpetas de profundidad y alguna a una sola. */
        var base = window.location.pathname.split('/Veterinaria2/')[0];
        window.location.href = base + '/Veterinaria2/index.php';
    }

    function cartelPropio() {
        var d = document.createElement('div');
        d.setAttribute('style',
            'position:fixed;inset:0;z-index:99999;background:rgba(0,0,0,.55);' +
            'display:flex;align-items:center;justify-content:center;');
        var c = document.createElement('div');
        c.setAttribute('style',
            'background:#fff;max-width:420px;padding:24px;border-radius:8px;' +
            'font-family:system-ui,sans-serif;text-align:center;');
        var t = document.createElement('h5');
        t.textContent = 'Tu sesion vencio';
        var p = document.createElement('p');
        p.textContent = 'Por seguridad hay que volver a iniciar sesion. ' +
                        'Lo que no estaba guardado se pierde.';
        var b = document.createElement('button');
        b.textContent = 'Volver a entrar';
        b.setAttribute('style',
            'margin-top:8px;padding:8px 18px;border:0;border-radius:6px;' +
            'background:#405189;color:#fff;cursor:pointer;');
        b.onclick = volverAEntrar;
        c.appendChild(t); c.appendChild(p); c.appendChild(b);
        d.appendChild(c);
        document.body.appendChild(d);
    }

    jQuery(document).ajaxError(function (evento, xhr) {

        if (!xhr || xhr.status !== 401) { return; }
        if (yaAviso) { return; }
        yaAviso = true;

        /* Las grillas se quedan con el cartel "Procesando..." puesto, porque
           DataTables lo saca cuando la respuesta llega bien. Se baja a mano:
           dejarlo ahi es justamente lo que parece que esta cargando. */
        try {
            jQuery('.dataTables_processing, .dt-processing').hide();
        } catch (e) {}

        if (typeof Swal !== 'undefined') {
            Swal.fire({
                title: 'Tu sesion vencio',
                text: 'Por seguridad hay que volver a iniciar sesion. ' +
                      'Lo que no estaba guardado se pierde.',
                icon: 'warning',
                confirmButtonText: 'Volver a entrar',
                allowOutsideClick: false,
                allowEscapeKey: false
            }).then(volverAEntrar);
        } else {
            cartelPropio();
        }
    });

})();
