<?php
/* =========================================================================
   LA CAMPANA DE NOTIFICACIONES

   Antes esto eran las notificaciones de ejemplo que trae la plantilla
   Velzon: Angela Bernier, James Lemire, "Your Elite author Graphic
   Optimization reward is ready", cuatro avatares de gente que no existe y un
   3 rojo fijo escrito a mano. Se veian iguales para todos los usuarios y no
   cambiaban nunca.

   Ahora sale de dbo.Notificaciones. Las escribe SQL Server dentro de los
   procedimientos de aprobacion, en la misma transaccion que el cambio de
   estado: no puede pasar que una solicitud avance sin avisar.

   Este archivo es un fragmento que incluye vistas/html/header.php, o sea que
   esta en TODAS las paginas. Por eso:

   - la lista se pinta del lado del servidor en la primera carga (nada
     parpadea ni espera a un ajax);
   - el refresco usa fetch() y no jQuery: este fragmento entra en el <head>,
     arriba, y jQuery recien se carga al final de la pagina (html/js.php).
     Un $ aca seria "undefined".
   ========================================================================= */
require_once(__DIR__ . "/../../modelos/Notificaciones.php");

$_noti      = new Notificaciones();
$_lista     = array();
$_sin_leer  = 0;

/* Si la consulta falla, la campana se dibuja vacia y el detalle va al log:
   una pagina entera no se cae porque no se pudo leer un aviso. */
try {
    $_lista    = $_noti->get_notificaciones($_SESSION["codusu"], 0);
    $_sin_leer = $_noti->contar_sin_leer($_SESSION["codusu"]);
} catch (Exception $e) {
    error_log('[notificaciones] no se pudieron leer: ' . $e->getMessage());
}

/* "hace 5 minutos" en vez de una fecha: en una campana importa hace cuanto,
   no el dia exacto. */
if (!function_exists('hace_cuanto')) {
    function hace_cuanto($fecha) {
        if (!$fecha) { return ''; }
        $t = strtotime($fecha);
        if (!$t) { return ''; }

        $s = time() - $t;
        if ($s < 60)     { return 'recien'; }
        if ($s < 3600)   { return 'hace ' . floor($s / 60) . ' min'; }
        if ($s < 86400)  { return 'hace ' . floor($s / 3600) . ' h'; }
        if ($s < 604800) { return 'hace ' . floor($s / 86400) . ' d'; }
        return date('d/m/Y', $t);
    }
}
?>
                <div class="dropdown topbar-head-dropdown ms-1 header-item" id="notificationDropdown">
                    <button type="button" class="btn btn-icon btn-topbar material-shadow-none btn-ghost-secondary rounded-circle" id="page-header-notifications-dropdown" data-bs-toggle="dropdown" data-bs-auto-close="outside" aria-haspopup="true" aria-expanded="false">
                        <i class='bx bx-bell fs-22'></i>
                        <!-- El numerito arranca oculto si no hay nada sin leer: un
                             globo rojo con un 0 adentro es ruido. -->
                        <span id="noti-badge"
                              class="position-absolute topbar-badge fs-10 translate-middle badge rounded-pill bg-danger"
                              <?php if ($_sin_leer == 0) { echo 'style="display:none"'; } ?>><?php echo (int)$_sin_leer; ?></span>
                    </button>

                    <div class="dropdown-menu dropdown-menu-lg dropdown-menu-end p-0" aria-labelledby="page-header-notifications-dropdown">

                        <div class="dropdown-head bg-primary bg-pattern rounded-top">
                            <div class="p-3">
                                <div class="row align-items-center">
                                    <div class="col">
                                        <h6 class="m-0 fs-16 fw-semibold text-white">Notificaciones</h6>
                                    </div>
                                    <div class="col-auto">
                                        <span id="noti-resumen" class="badge bg-light text-body fs-13">
                                            <?php echo (int)$_sin_leer; ?> sin leer
                                        </span>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <div class="py-2 ps-2">
                            <div data-simplebar style="max-height: 300px;" class="pe-2" id="noti-lista">
<?php if (count($_lista) === 0) { ?>
                                <div class="text-center p-4" id="noti-vacio">
                                    <i class="bx bx-bell-off fs-24 text-muted"></i>
                                    <p class="text-muted mb-0 mt-2">No tenes notificaciones.</p>
                                </div>
<?php } else {
        foreach ($_lista as $n) {
            $leida = ((int)$n["leida"] === 1);
?>
                                <div class="text-reset notification-item d-block dropdown-item position-relative <?php echo $leida ? '' : 'bg-light-subtle'; ?>"
                                     data-codigo="<?php echo (int)$n["codigo_notificacion"]; ?>">
                                    <div class="d-flex">
                                        <div class="avatar-xs me-3 flex-shrink-0">
                                            <span class="avatar-title bg-info-subtle text-info rounded-circle fs-16">
                                                <span class="material-symbols-outlined fs-16"><?php
                                                    echo htmlspecialchars($n["icono"] ? $n["icono"] : 'notifications', ENT_QUOTES, 'UTF-8'); ?></span>
                                            </span>
                                        </div>
                                        <div class="flex-grow-1">
                                            <!-- La url base la pone el procedimiento que crea el
                                                 aviso; aca se le pega el registro concreto para que
                                                 el click abra ESA solicitud y no el listado entero.

                                                 El numero va en la url y el modulo lo lee al cargar
                                                 (ver funciones_solicitudes.js). No se arma aca el
                                                 enlace al modal porque el modal vive en otra pagina
                                                 y todavia no existe cuando se pinta la campana.

                                                 htmlspecialchars igual: el dia que una url salga de
                                                 algo que escribio un usuario, no tiene que poder
                                                 cerrar el atributo. -->
                                            <?php
                                                $_url = $n["url"] ? $n["url"] : '#';

                                                /* Que parametro lee cada modulo al cargar. Va el
                                                   CODIGO interno y no el numero: es la clave real, y
                                                   cada controlador sabe traducirlo. */
                                                $_param = null;
                                                if ($n["origen"] === 'SOLICITUD_COMPRA') { $_param = 'solicitud'; }
                                                elseif ($n["origen"] === 'COMPRA')       { $_param = 'compra'; }

                                                if ($_param !== null && $n["codigo_origen"]) {
                                                    $_url .= (strpos($_url, '?') === false ? '?' : '&')
                                                           . $_param . '=' . (int)$n["codigo_origen"];
                                                }
                                            ?>
                                            <a href="<?php echo htmlspecialchars($_url, ENT_QUOTES, 'UTF-8'); ?>" class="stretched-link">
                                                <h6 class="mt-0 mb-1 fs-13 fw-semibold"><?php
                                                    echo htmlspecialchars($n["titulo"], ENT_QUOTES, 'UTF-8'); ?></h6>
                                            </a>
                                            <p class="mb-1 fs-12 text-muted"><?php
                                                echo htmlspecialchars($n["mensaje"], ENT_QUOTES, 'UTF-8'); ?></p>
                                            <p class="mb-0 fs-11 fw-medium text-uppercase text-muted">
                                                <span><i class="mdi mdi-clock-outline"></i> <?php
                                                    echo htmlspecialchars(hace_cuanto($n["fecha_alta"]), ENT_QUOTES, 'UTF-8'); ?></span>
                                            </p>
                                        </div>
                                    </div>
                                </div>
<?php   }
   } ?>
                            </div>

                            <div class="my-2 text-center">
                                <button type="button" class="btn btn-soft-success waves-effect waves-light" id="noti-marcar-todas">
                                    Marcar todas como leidas
                                </button>
                            </div>
                        </div>
                    </div>
                </div>

<script>
/* =========================================================================
   Refresco de la campana.

   Sin jQuery a proposito: este fragmento entra arriba de la pagina y jQuery
   se carga al final, asi que aca $ todavia no existe.

   Solo se pide el CONTADOR cada minuto, no la lista entera: es una consulta
   de una linea y es lo unico que se ve sin abrir el dropdown. La lista se
   vuelve a pedir recien cuando alguien lo abre.
   ========================================================================= */
(function () {

    /* Desde vistas/<modulo>/ hasta controladores/. Todas las paginas que
       incluyen este fragmento estan a esa profundidad. */
    var URL = '../../controladores/notificaciones.php';

    var badge   = document.getElementById('noti-badge');
    var resumen = document.getElementById('noti-resumen');
    var lista   = document.getElementById('noti-lista');
    var boton   = document.getElementById('noti-marcar-todas');

    if (!badge || !lista) { return; }

    function pintarContador(n) {
        n = parseInt(n, 10) || 0;
        badge.textContent = n;
        badge.style.display = n > 0 ? '' : 'none';
        if (resumen) { resumen.textContent = n + ' sin leer'; }
    }

    function contar() {
        fetch(URL + '?op=contar', { credentials: 'same-origin' })
            .then(function (r) { return r.ok ? r.json() : null; })
            .then(function (d) { if (d && d.sin_leer !== undefined) { pintarContador(d.sin_leer); } })
            .catch(function () { /* sin conexion: se deja el numero que estaba */ });
    }

    /* Marcar todas: primero el servidor, despues la pantalla. Al reves, un
       fallo dejaria la campana en cero con las notificaciones sin leer. */
    if (boton) {
        boton.addEventListener('click', function () {
            fetch(URL + '?op=leer', {
                method: 'POST',
                credentials: 'same-origin',
                headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
                body: ''
            })
            .then(function (r) { return r.ok ? r.json() : null; })
            .then(function (d) {
                if (!d || d.success !== true) { return; }
                pintarContador(0);
                Array.prototype.forEach.call(
                    lista.querySelectorAll('.notification-item'),
                    function (el) { el.classList.remove('bg-light-subtle'); });
            })
            .catch(function () { /* queda como estaba */ });
        });
    }

    /* Al hacer click en una, se marca esa sola. El enlace sigue su camino:
       no se cancela el click. */
    lista.addEventListener('click', function (e) {
        var item = e.target.closest ? e.target.closest('.notification-item') : null;
        if (!item || !item.dataset.codigo) { return; }

        fetch(URL + '?op=leer', {
            method: 'POST',
            credentials: 'same-origin',
            headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
            body: 'codigo_notificacion=' + encodeURIComponent(item.dataset.codigo)
        }).catch(function () {});
    });

    setInterval(contar, 60000);
})();
</script>
