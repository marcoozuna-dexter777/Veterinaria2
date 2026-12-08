/* =====================================================================
   RETENCIONES SUFRIDAS

   El total del modal se suma en ENTEROS DE DIEZMILESIMOS y no en
   decimales: en JavaScript 0.1 + 0.2 da 0.30000000000000004, y un total
   que no coincide con la suma de sus dos partes es lo que hace que
   alguien deje de creerle a la pantalla.
   ===================================================================== */
(function () {
    "use strict";

    var URL = "../../controladores/retenciones.php";
    var $ = function (id) { return document.getElementById(id); };

    if (!$("rt_cuerpo")) { return; }   /* no es esta pantalla */

    function imp(v) {
        var n = parseFloat(v);
        if (isNaN(n)) { return "—"; }
        var dec = Math.abs(n - Math.round(n)) > 0.004 ? 2 : 0;
        return n.toLocaleString("es-PY", { minimumFractionDigits: dec,
                                          maximumFractionDigits: dec });
    }

    /* Mismo criterio que el controlador: la coma manda; sin coma, un punto
       seguido de exactamente tres digitos es separador de miles. Si los dos
       lados no leyeran igual, el total del modal diria una cosa y lo
       guardado seria otra. */
    function leer(txt) {
        var v = String(txt == null ? "" : txt).trim();
        if (v === "") { return 0; }
        if (v.indexOf(",") !== -1) {
            v = v.split(".").join("").replace(",", ".");
        } else if (v.split(".").length - 1 > 1) {
            v = v.split(".").join("");
        } else if (/^-?\d{1,3}(\.\d{3})$/.test(v)) {
            v = v.split(".").join("");
        }
        return /^-?\d+(\.\d+)?$/.test(v) ? Math.round(parseFloat(v) * 10000) : NaN;
    }

    function aviso(texto, clase, donde) {
        var a = $(donde || "rt_aviso");
        if (!texto) { a.className = "alert d-none"; a.textContent = ""; return; }
        a.className = "alert alert-" + (clase || "danger");
        a.textContent = texto;
    }

    /* innerHTML con datos de la base abre la puerta a que un nombre de
       cliente con < o & rompa la tabla. Se arma con nodos. */
    function celda(fila, texto, clase) {
        var td = document.createElement("td");
        if (clase) { td.className = clase; }
        td.textContent = texto;
        fila.appendChild(td);
        return td;
    }

    function pedir(op, datos, query) {
        var opciones = { credentials: "same-origin" };
        var url = URL + "?op=" + op + (query || "");
        if (datos) {
            var f = new FormData();
            f.append("csrf", $("rt_csrf").value);
            for (var k in datos) {
                if (Object.prototype.hasOwnProperty.call(datos, k)) { f.append(k, datos[k]); }
            }
            opciones.method = "POST";
            opciones.body = f;
        }
        return fetch(url, opciones).then(function (r) {
            if (r.status === 401) { throw new Error("sesion"); }
            return r.json().catch(function () {
                throw new Error("El servidor no contestó en JSON.");
            }).then(function (d) {
                if (!d.success) { throw new Error(d.error || "No se pudo."); }
                return d;
            });
        });
    }

    /* ---------------- la grilla ---------------- */
    var clientes = [];

    function combos(lista) {
        clientes = lista;
        var destinos = ["rt_fcliente", "rt_cliente"];
        for (var j = 0; j < destinos.length; j++) {
            var s = $(destinos[j]), antes = s.value;
            while (s.options.length > 1) { s.remove(1); }
            for (var i = 0; i < lista.length; i++) {
                var o = document.createElement("option");
                o.value = lista[i].codclie;
                o.textContent = lista[i].nombre + (lista[i].ruc ? "  (" + lista[i].ruc + ")" : "");
                s.appendChild(o);
            }
            s.value = antes;
        }
    }

    function pintar(filas) {
        var c = $("rt_cuerpo");
        c.textContent = "";
        if (!filas.length) {
            var tr0 = c.insertRow();
            celda(tr0, "No hay comprobantes cargados en este período.", "text-muted").colSpan = 9;
            return;
        }
        for (var i = 0; i < filas.length; i++) {
            var f = filas[i], tr = c.insertRow();
            if (f.anulada === "SI") { tr.className = "anul"; }
            celda(tr, f.numero_comprobante, "rt-cod");
            celda(tr, String(f.fecha).substring(0, 10), "rt-cod");
            celda(tr, f.cliente || "—");
            celda(tr, f.venta || "—", "rt-cod");
            celda(tr, parseFloat(f.iva_retenido) ? imp(f.iva_retenido) : "", "rt-imp");
            celda(tr, parseFloat(f.ire_retenido) ? imp(f.ire_retenido) : "", "rt-imp");
            celda(tr, imp(f.total), "rt-imp fw-bold");
            celda(tr, f.numero_asiento ? "N° " + f.numero_asiento : "—", "rt-cod");

            var td = celda(tr, "");
            if (f.anulada === "NO") {
                var b = document.createElement("button");
                b.type = "button";
                b.className = "btn btn-sm btn-outline-danger py-0";
                b.textContent = "Anular";
                b.dataset.anular = f.codigo_retencion;
                b.dataset.nro = f.numero_comprobante;
                td.appendChild(b);
            } else if (f.motivo_anulacion) {
                td.title = f.motivo_anulacion;
                td.textContent = "anulada";
                td.className = "small text-muted";
            }
        }
    }

    function cargar() {
        var q = "&desde=" + encodeURIComponent($("rt_desde").value)
              + "&hasta=" + encodeURIComponent($("rt_hasta").value)
              + "&codclie=" + encodeURIComponent($("rt_fcliente").value)
              + "&texto=" + encodeURIComponent($("rt_texto").value)
              + "&ver_anuladas=" + ($("rt_ver_anul").checked ? "SI" : "NO");

        pedir("listar", null, q)
            .then(function (d) {
                aviso("");
                combos(d.clientes || []);
                pintar(d.filas || []);
                var t = d.totales || {};
                $("rt_t_iva").textContent = imp(t.iva);
                $("rt_t_ire").textContent = imp(t.ire);
                $("rt_t_tot").textContent = imp(t.total);
            })
            .catch(function (e) {
                if (e.message === "sesion") { return; }
                $("rt_cuerpo").textContent = "";
                var tr = $("rt_cuerpo").insertRow();
                celda(tr, "No se pudo cargar.", "text-muted").colSpan = 9;
                aviso(e.message, "danger");
            });
    }

    /* ---------------- el total del modal ---------------- */
    function recalcular() {
        var a = leer($("rt_iva").value), b = leer($("rt_ire").value);
        if (isNaN(a) || isNaN(b)) {
            $("rt_total").textContent = "—";
            return;
        }
        $("rt_total").textContent = imp((a + b) / 10000);
    }

    /* ---------------- acciones ---------------- */
    var modal = null;

    $("rt_nuevo").addEventListener("click", function () {
        aviso("", null, "rt_mod_aviso");
        $("rt_numero").value = "";
        $("rt_fecha").value  = new Date().toISOString().substring(0, 10);
        $("rt_cliente").value = "";
        $("rt_iva").value = "";
        $("rt_ire").value = "";
        $("rt_obs").value = "";
        while ($("rt_venta").options.length > 1) { $("rt_venta").remove(1); }
        recalcular();
        if (!modal) { modal = new bootstrap.Modal($("rt_modal")); }
        modal.show();
    });

    /* Las ventas se traen al elegir el cliente: traerlas todas de entrada
       seria bajar la tabla entera para usar una. */
    $("rt_cliente").addEventListener("change", function () {
        var s = $("rt_venta");
        while (s.options.length > 1) { s.remove(1); }
        if (!this.value) { return; }

        pedir("ventas", null, "&codclie=" + encodeURIComponent(this.value))
            .then(function (d) {
                var v = d.ventas || [];
                for (var i = 0; i < v.length; i++) {
                    var o = document.createElement("option");
                    o.value = v[i].codigo_venta;
                    o.textContent = "N° " + v[i].numero_venta + "  ·  "
                                  + String(v[i].fecha).substring(0, 10)
                                  + "  ·  " + imp(v[i].total);
                    s.appendChild(o);
                }
            })
            .catch(function (e) {
                if (e.message !== "sesion") { aviso(e.message, "warning", "rt_mod_aviso"); }
            });
    });

    $("rt_iva").addEventListener("input", recalcular);
    $("rt_ire").addEventListener("input", recalcular);

    $("rt_guardar").addEventListener("click", function () {
        var a = leer($("rt_iva").value), b = leer($("rt_ire").value);
        if (isNaN(a) || isNaN(b)) {
            aviso("Revisá los importes: hay algo que no es un número.", "danger", "rt_mod_aviso");
            return;
        }
        if (a + b <= 0) {
            aviso("El comprobante tiene que retener algo: IVA, IRE o las dos cosas.",
                  "danger", "rt_mod_aviso");
            return;
        }

        $("rt_guardar").disabled = true;
        pedir("guardar", {
            numero: $("rt_numero").value,
            fecha: $("rt_fecha").value,
            codclie: $("rt_cliente").value,
            codigo_venta: $("rt_venta").value,
            iva: $("rt_iva").value,
            ire: $("rt_ire").value,
            observacion: $("rt_obs").value
        })
            .then(function (d) {
                var r = d.resultado || {};
                modal.hide();
                aviso("Comprobante cargado y asentado. Asiento N° " + r.numero_asiento
                    + " por " + imp(r.total) + ".", "success");
                cargar();
            })
            .catch(function (e) {
                if (e.message !== "sesion") { aviso(e.message, "danger", "rt_mod_aviso"); }
            })
            .then(function () { $("rt_guardar").disabled = false; });
    });

    $("rt_cuerpo").addEventListener("click", function (ev) {
        var b = ev.target.closest("button[data-anular]");
        if (!b) { return; }

        var motivo = window.prompt("¿Por qué se anula el comprobante " + b.dataset.nro + "?\n\n"
                                 + "El motivo queda en el asiento contrario, que no se borra nunca.");
        if (motivo === null) { return; }
        if (!motivo.trim()) { aviso("Hay que escribir el motivo.", "warning"); return; }

        pedir("anular", { codigo_retencion: b.dataset.anular, motivo: motivo.trim() })
            .then(function () {
                aviso("Comprobante anulado y asiento revertido.", "success");
                cargar();
            })
            .catch(function (e) { if (e.message !== "sesion") { aviso(e.message, "danger"); } });
    });

    var filtros = ["rt_desde", "rt_hasta", "rt_fcliente", "rt_ver_anul"];
    for (var i = 0; i < filtros.length; i++) {
        $(filtros[i]).addEventListener("change", cargar);
    }

    /* El texto no dispara en cada tecla: una consulta por letra. */
    var tim = null;
    $("rt_texto").addEventListener("input", function () {
        clearTimeout(tim);
        tim = setTimeout(cargar, 400);
    });

    document.addEventListener("DOMContentLoaded", cargar);
})();
