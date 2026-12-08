<?php
/* =========================================================================
   EL PAPEL

   Pagina aparte, sin la plantilla del sistema: lo que se ve en pantalla es
   exactamente lo que sale por la impresora. Meter esto dentro del layout
   obligaria a pelear con el menu, la barra y los estilos del tema en cada
   impresion.

   Se imprime lo que esta GUARDADO en el documento, no una consulta armada
   ahora: el certificado de vacunacion muestra las aplicaciones que la
   mascota tenia a la fecha de emision. Reimprimir uno de hace tres meses
   tiene que decir lo mismo que se firmo ese dia.
   ========================================================================= */
require_once("../../conexion/conexion.php");
require_once("../../modelos/Documentos.php");

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");
    exit;
}

$numero = isset($_GET["numero"]) ? trim((string)$_GET["numero"]) : '';

$dc = new Documentos();
$d  = $numero === '' ? null : $dc->get_documento($numero);

$cab = $d === null ? null : $d["cabecera"];

function h($v) {
    return htmlspecialchars((string)$v, ENT_QUOTES, 'UTF-8');
}

/* UN DATO DE CONFIGURACION QUE TODAVIA NO SE CARGO.

   configuracion_inicial.sql siembra las seis claves de la clinica con el
   texto 'PONER_AQUI', que es la marca que usa todo el sistema para decir
   "esto falta": la pantalla de Configuracion ya lo trata asi y las pinta en
   rojo. Esta pagina no lo sabia y preguntaba solo si el valor estaba vacio,
   asi que 'PONER_AQUI' pasaba el control y SE IMPRIMIA. Una receta salia con
   "PONER_AQUI" donde va el nombre de la veterinaria, el RUC y el telefono.

   Un hueco es un olvido; un papel firmado que dice PONER_AQUI es otra cosa.
   Para esta pagina, entonces, no cargado es: NULL, vacio o PONER_AQUI. */
function cargado($v) {
    $v = trim((string)$v);
    return $v !== '' && strcasecmp($v, 'PONER_AQUI') !== 0;
}

/* '2026-09-27' -> '27 de setiembre de 2026'. Se parte el texto: construir un
   DateTime para esto seria mas maquinaria de la que el problema pide. */
function fecha_larga($v) {
    static $meses = array(1=>'enero','febrero','marzo','abril','mayo','junio','julio',
                          'agosto','setiembre','octubre','noviembre','diciembre');
    $p = explode('-', substr((string)$v, 0, 10));
    if (count($p) !== 3) { return (string)$v; }
    return (int)$p[2] . ' de ' . $meses[(int)$p[1]] . ' de ' . $p[0];
}

function fecha_corta($v) {
    $p = explode('-', substr((string)$v, 0, 10));
    if (count($p) !== 3) { return (string)$v; }
    return $p[2] . '/' . $p[1] . '/' . $p[0];
}

function edad_texto($meses) {
    if ($meses === null || $meses === '') { return '—'; }
    $meses = (int)$meses;
    if ($meses < 12) { return $meses . ($meses === 1 ? ' mes' : ' meses'); }
    $a = intdiv($meses, 12); $m = $meses % 12;
    return $a . ($a === 1 ? ' año' : ' años') . ($m > 0 ? ' y ' . $m . ($m === 1 ? ' mes' : ' meses') : '');
}

function sexo_texto($s) {
    if ($s === 'M') { return 'Macho'; }
    if ($s === 'H' || $s === 'F') { return 'Hembra'; }
    return '—';
}

$TITULOS = array(
    'RECETA'          => 'RECETA',
    'CERT_VACUNACION' => 'CERTIFICADO DE VACUNACIÓN',
    'CERT_SALUD'      => 'CERTIFICADO DE SALUD',
    'CONSTANCIA'      => 'CONSTANCIA'
);
?>
<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?php echo $cab === null ? 'Documento' : h($cab["numero_documento"]); ?></title>
<style>
  /* Una hoja A4 con margenes de verdad: lo que se ve es lo que se imprime. */
  * { box-sizing: border-box; }
  body {
    font-family: Georgia, 'Times New Roman', serif;
    color: #111; background: #e5e7eb; margin: 0; padding: 1.5rem;
    font-size: 12pt; line-height: 1.5;
  }
  .hoja {
    background: #fff; width: 21cm; min-height: 29.7cm; margin: 0 auto;
    padding: 2cm 2.2cm; box-shadow: 0 2px 12px rgba(0,0,0,.15);
  }

  .barra { width: 21cm; margin: 0 auto .8rem; text-align: right; font-family: system-ui, sans-serif; }
  .barra button, .barra a {
    font-size: 10pt; padding: .45rem .9rem; border: 1px solid #94a3b8;
    background: #fff; border-radius: .3rem; cursor: pointer; text-decoration: none; color: #111;
  }

  .encabezado { border-bottom: 2px solid #111; padding-bottom: .7rem; margin-bottom: 1.2rem; }
  .encabezado .nombre { font-size: 17pt; font-weight: bold; letter-spacing: .02em; }
  .encabezado .datos  { font-size: 9.5pt; color: #374151; margin-top: .2rem; }

  h1 { font-size: 14pt; text-align: center; letter-spacing: .08em; margin: 1.4rem 0 .3rem; }
  .numero { text-align: center; font-size: 9.5pt; color: #4b5563; margin-bottom: 1.4rem; }

  .ficha { border: 1px solid #d1d5db; padding: .7rem .9rem; margin-bottom: 1.2rem; font-size: 10.5pt; }
  .ficha table { width: 100%; border-collapse: collapse; }
  .ficha td { padding: .12rem .4rem; vertical-align: top; }
  .ficha .et { color: #4b5563; width: 22%; }

  .cuerpo { text-align: justify; margin-bottom: 1.4rem; }

  table.detalle { width: 100%; border-collapse: collapse; font-size: 10.5pt; margin-bottom: 1.2rem; }
  table.detalle th, table.detalle td { border: 1px solid #9ca3af; padding: .35rem .5rem; text-align: left; }
  table.detalle th { background: #f3f4f6; }

  .rp { font-size: 20pt; font-weight: bold; margin-bottom: .3rem; }

  .firma { margin-top: 3.5cm; text-align: center; }
  .firma .linea { border-top: 1px solid #111; width: 8cm; margin: 0 auto .25rem; }
  .firma .nombre { font-weight: bold; }
  .firma .mat { font-size: 10pt; color: #374151; }

  .lugar { margin-top: 2rem; font-size: 11pt; }
  .pie { margin-top: 1.5rem; padding-top: .5rem; border-top: 1px solid #d1d5db;
         font-size: 9pt; color: #4b5563; text-align: center; }

  .anulado {
    border: 3px solid #b91c1c; color: #b91c1c; font-weight: bold; text-align: center;
    padding: .5rem; margin-bottom: 1rem; letter-spacing: .1em; font-family: system-ui, sans-serif;
  }
  .falta { color: #b91c1c; }

  @media print {
    body { background: #fff; padding: 0; }
    .hoja { width: auto; min-height: 0; margin: 0; padding: 1.5cm; box-shadow: none; }
    .barra { display: none; }
  }
</style>
</head>
<body>

<div class="barra">
  <button type="button" onclick="window.print()">Imprimir</button>
  <a href="./">Volver</a>
</div>

<div class="hoja">
<?php if ($cab === null): ?>

  <h1>DOCUMENTO NO ENCONTRADO</h1>
  <p class="cuerpo">No existe un documento con el número <b><?php echo h($numero); ?></b>.</p>

<?php else:
    $c = $d["clinica"];
    $nombre_clinica = ($c && cargado($c["clinica_nombre"]))
        ? $c["clinica_nombre"] : 'VETERINARIA';

    $lineas_datos = array();
    if ($c) {
        if (cargado($c["clinica_direccion"])) { $lineas_datos[] = $c["clinica_direccion"]; }
        if (cargado($c["clinica_telefono"]))  { $lineas_datos[] = 'Tel. ' . $c["clinica_telefono"]; }
        if (cargado($c["clinica_ruc"]))       { $lineas_datos[] = 'RUC ' . $c["clinica_ruc"]; }
    }
?>

  <?php if ((int)$cab["anulado"] === 1): ?>
    <div class="anulado">
      DOCUMENTO ANULADO<?php
        echo trim((string)$cab["motivo_anulacion"]) !== ''
            ? ' — ' . h($cab["motivo_anulacion"]) : ''; ?>
    </div>
  <?php endif; ?>

  <div class="encabezado">
    <?php /* Si el nombre no se cargo, el titulo generico va en rojo tambien:
             "VETERINARIA" en negrita arriba de un certificado parece un
             nombre de verdad, y no lo es. */ ?>
    <div class="nombre<?php echo ($c && cargado($c["clinica_nombre"])) ? '' : ' falta'; ?>"><?php
        echo h($nombre_clinica); ?></div>
    <div class="datos">
      <?php echo count($lineas_datos) > 0
          ? h(implode(' · ', $lineas_datos))
          : '<span class="falta">Faltan los datos de la veterinaria: cargalos en Configuración.</span>'; ?>
    </div>
  </div>

  <h1><?php echo h(isset($TITULOS[$cab["tipo"]]) ? $TITULOS[$cab["tipo"]] : $cab["tipo"]); ?></h1>
  <div class="numero">
    Nº <?php echo h($cab["numero_documento"]); ?> ·
    <?php echo h(fecha_larga($cab["fecha"])); ?>
    <?php if ($cab["vigencia_hasta"]): ?>
      · válido hasta el <?php echo h(fecha_corta($cab["vigencia_hasta"])); ?>
    <?php endif; ?>
  </div>

  <div class="ficha">
    <table>
      <tr>
        <td class="et">Paciente</td>
        <td><b><?php echo h($cab["nommasc"]); ?></b></td>
        <td class="et">Especie / raza</td>
        <td><?php echo h($cab["nombre_especie"] ?: '—'); ?><?php
            echo $cab["nombre_raza"] ? ' / ' . h($cab["nombre_raza"]) : ''; ?></td>
      </tr>
      <tr>
        <td class="et">Sexo</td>
        <td><?php echo h(sexo_texto($cab["sexo"])); ?><?php
            echo (int)$cab["castrado"] === 1 ? ' (castrado)' : ''; ?></td>
        <td class="et">Edad</td>
        <td><?php echo h(edad_texto($cab["edad_meses"])); ?></td>
      </tr>
      <tr>
        <td class="et">Color</td>
        <td><?php echo h($cab["color"] ?: '—'); ?></td>
        <td class="et">Peso</td>
        <td><?php echo $cab["peso_actual"] ? h($cab["peso_actual"]) . ' kg' : '—'; ?></td>
      </tr>
      <?php if ($cab["microchip"]): ?>
      <tr>
        <td class="et">Microchip</td>
        <td colspan="3"><?php echo h($cab["microchip"]); ?></td>
      </tr>
      <?php endif; ?>
      <tr>
        <td class="et">Propietario</td>
        <td><?php echo h($cab["nomclie"] ?: '—'); ?></td>
        <td class="et">Documento</td>
        <td><?php echo h($cab["documento"] ?: '—'); ?></td>
      </tr>
      <?php if ($cab["direclie"] || $cab["telclie"]): ?>
      <tr>
        <td class="et">Domicilio</td>
        <td><?php echo h($cab["direclie"] ?: '—'); ?></td>
        <td class="et">Teléfono</td>
        <td><?php echo h($cab["telclie"] ?: '—'); ?></td>
      </tr>
      <?php endif; ?>
      <?php if ($cab["diagnostico"]): ?>
      <tr>
        <td class="et">Diagnóstico</td>
        <td colspan="3"><?php echo h($cab["diagnostico"]); ?></td>
      </tr>
      <?php endif; ?>
    </table>
  </div>

  <?php if (trim((string)$cab["cuerpo"]) !== ''): ?>
    <div class="cuerpo"><?php echo nl2br(h($cab["cuerpo"])); ?></div>
  <?php endif; ?>

  <?php /* ---------------- LA RECETA ---------------- */ ?>
  <?php if (count($d["detalle"]) > 0): ?>
    <?php if ($cab["tipo"] === 'RECETA'): ?><div class="rp">℞</div><?php endif; ?>
    <table class="detalle">
      <thead>
        <tr>
          <th style="width:2rem">#</th>
          <th>Medicamento</th>
          <th style="width:5rem">Dosis</th>
          <th style="width:6rem">Cada</th>
          <th style="width:5.5rem">Durante</th>
          <th>Indicaciones</th>
        </tr>
      </thead>
      <tbody>
      <?php foreach ($d["detalle"] as $i => $l): ?>
        <tr>
          <td><?php echo $i + 1; ?></td>
          <td><b><?php echo h($l["descripcion"]); ?></b></td>
          <td><?php echo h($l["dosis"] ?: '—'); ?></td>
          <td><?php echo h($l["frecuencia"] ?: '—'); ?></td>
          <td><?php echo h($l["duracion"] ?: '—'); ?></td>
          <td><?php echo h($l["indicaciones"] ?: '—'); ?></td>
        </tr>
      <?php endforeach; ?>
      </tbody>
    </table>
  <?php endif; ?>

  <?php /* ---------------- EL CERTIFICADO DE VACUNACION ----------------
         Lo que la mascota tenia aplicado A LA FECHA del documento. Ver el
         comentario del encabezado. */ ?>
  <?php if ($cab["tipo"] === 'CERT_VACUNACION'): ?>
    <?php if (count($d["vacunas"]) > 0): ?>
      <table class="detalle">
        <thead>
          <tr>
            <th>Vacuna / desparasitación</th>
            <th style="width:6rem">Clase</th>
            <th style="width:5.5rem">Fecha</th>
            <th style="width:3.5rem">Dosis</th>
            <th style="width:6rem">Próxima</th>
            <th style="width:6rem">Lote</th>
          </tr>
        </thead>
        <tbody>
        <?php foreach ($d["vacunas"] as $v): ?>
          <tr>
            <td><b><?php echo h($v["nombre_tipo_vacuna"]); ?></b></td>
            <td><?php echo h($v["clase"]); ?></td>
            <td><?php echo h(fecha_corta($v["fecha"])); ?></td>
            <td><?php echo h($v["dosis_numero"] ?: '—'); ?></td>
            <td><?php echo $v["proxima_fecha"] ? h(fecha_corta($v["proxima_fecha"])) : '—'; ?></td>
            <td><?php echo h($v["numero_lote"] ?: '—'); ?></td>
          </tr>
        <?php endforeach; ?>
        </tbody>
      </table>
    <?php else: ?>
      <div class="cuerpo falta">
        Este certificado se emitió sin ninguna aplicación registrada a esa fecha.
      </div>
    <?php endif; ?>
  <?php endif; ?>

  <div class="lugar">
    <?php
      $ciudad = $c && cargado($c["clinica_ciudad"]) ? $c["clinica_ciudad"] : '';
      echo $ciudad !== '' ? h($ciudad) . ', ' : '';
      echo h(fecha_larga($cab["fecha"])) . '.';
    ?>
  </div>

  <div class="firma">
    <div class="linea"></div>
    <div class="nombre"><?php echo h($cab["veterinario"] ?: '—'); ?></div>
    <div class="mat">
      <?php echo cargado($cab["matricula"])
          ? 'Médico Veterinario · Mat. ' . h($cab["matricula"])
          : '<span class="falta">Sin matrícula cargada</span>'; ?>
    </div>
  </div>

  <?php if ($c && cargado($c["clinica_pie"])): ?>
    <div class="pie"><?php echo h($c["clinica_pie"]); ?></div>
  <?php endif; ?>

<?php endif; ?>
</div>

</body>
</html>
