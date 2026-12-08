<?php
/* =========================================================================
   PLANILLA DE INVENTARIO - escribir y leer el Excel del conteo

   El proyecto no tiene PhpSpreadsheet ni composer, y traer una libreria
   entera para dos operaciones concretas es mas de lo que hace falta. Esto
   escribe y lee UN formato: el de la planilla de conteo. No es una libreria
   de Excel y no pretende serlo.

   Un .xlsx es un ZIP con unos XML adentro. Para ESCRIBIR se arma el minimo
   que Excel acepta. Para LEER se abre sheet1.xml y, si existe,
   sharedStrings.xml: cuando alguien abre la planilla y la guarda, Excel
   reescribe los textos ahi, asi que hay que soportar las dos formas.

   Si la extension zip no esta habilitada en el PHP del servidor, escribir
   cae a CSV -que Excel abre igual- y leer avisa que hay que subir un CSV.
   ========================================================================= */

class PlanillaInventario {

    /* Las columnas de la planilla, en orden. 'edit' marca las que el que
       cuenta puede escribir; el resto va bloqueada. */
    private static function columnas($muestra_sistema) {
        $c = array(
            array('id',       'ID',           8,  false),
            array('codigo',   'CÓDIGO',       10, false),
            array('producto', 'PRODUCTO',     46, false),
            array('unidad',   'UNIDAD',       12, false),
            array('lote',     'LOTE',         16, false),
            array('venc',     'VENCIMIENTO',  14, false)
        );
        if ($muestra_sistema) {
            $c[] = array('sistema', 'SISTEMA', 12, false);
        }
        $c[] = array('cantidad',    'CANTIDAD CONTADA', 18, true);
        $c[] = array('observacion', 'OBSERVACIÓN',      34, true);
        return $c;
    }

    public static function hay_zip() {
        return class_exists('ZipArchive');
    }

    /* ---------------------------------------------------------------------
       ESCRIBIR
       $cab   = array('numero_inventario', 'deposito', 'fecha', 'ciego')
       $filas = lo que devuelve buscar_planilla_inventario
       Devuelve el binario del archivo.
       --------------------------------------------------------------------- */
    public static function escribir($cab, $filas) {
        $muestra = empty($cab['ciego']);
        $cols    = self::columnas($muestra);

        if (!self::hay_zip()) {
            return array('tipo' => 'csv', 'contenido' => self::escribir_csv($cab, $filas, $cols));
        }
        return array('tipo' => 'xlsx', 'contenido' => self::escribir_xlsx($cab, $filas, $cols));
    }

    private static function escribir_csv($cab, $filas, $cols) {
        /* BOM: sin esto Excel abre el CSV en latin-1 y rompe los acentos. */
        $out = "\xEF\xBB\xBF";
        $out .= self::csv_linea(array($cab['numero_inventario'], $cab['deposito'], $cab['fecha'])) . "\r\n";

        $titulos = array();
        foreach ($cols as $c) { $titulos[] = $c[1]; }
        $out .= self::csv_linea($titulos) . "\r\n";

        foreach ($filas as $f) {
            $out .= self::csv_linea(self::valores_fila($f, $cols)) . "\r\n";
        }
        return $out;
    }

    private static function csv_linea($valores) {
        $partes = array();
        foreach ($valores as $v) {
            $v = (string)$v;
            $partes[] = '"' . str_replace('"', '""', $v) . '"';
        }
        return implode(';', $partes);
    }

    /* Los valores de una fila, en el orden de las columnas. */
    private static function valores_fila($f, $cols) {
        $v = array();
        foreach ($cols as $c) {
            switch ($c[0]) {
                case 'id':          $v[] = $f['codigo_detalle_inventario']; break;
                case 'codigo':      $v[] = $f['codigo_producto']; break;
                case 'producto':    $v[] = $f['nombre_producto']; break;
                case 'unidad':      $v[] = isset($f['unidad']) ? $f['unidad'] : ''; break;
                case 'lote':        $v[] = isset($f['lote']) ? $f['lote'] : ''; break;
                case 'venc':        $v[] = self::fecha_corta($f['vencimiento']); break;
                case 'sistema':     $v[] = ($f['cantidad_sistema'] === null ? '' : self::num($f['cantidad_sistema'])); break;
                default:            $v[] = ''; break;   // cantidad y observacion van vacias
            }
        }
        return $v;
    }

    private static function fecha_corta($v) {
        if (!$v) { return ''; }
        $m = array();
        if (preg_match('/^(\d{4})-(\d{2})-(\d{2})/', (string)$v, $m)) {
            return $m[3] . '/' . $m[2] . '/' . $m[1];
        }
        return (string)$v;
    }

    /* 5.0000 -> "5" ; 2.5000 -> "2.5". Sin ceros de mas. */
    private static function num($v) {
        $n = (float)$v;
        $s = rtrim(rtrim(number_format($n, 4, '.', ''), '0'), '.');
        return $s === '' || $s === '-' ? '0' : $s;
    }

    private static function x($s) {
        return htmlspecialchars((string)$s, ENT_QUOTES | ENT_XML1, 'UTF-8');
    }

    /* Numero de columna (0) a letra de Excel (A). */
    private static function letra($i) {
        $s = '';
        $i++;
        while ($i > 0) {
            $r = ($i - 1) % 26;
            $s = chr(65 + $r) . $s;
            $i = (int)(($i - $r) / 26);
        }
        return $s;
    }

    private static function escribir_xlsx($cab, $filas, $cols) {
        $tmp = tempnam(sys_get_temp_dir(), 'inv');
        $zip = new ZipArchive();
        if ($zip->open($tmp, ZipArchive::OVERWRITE) !== true) {
            throw new Exception('No se pudo crear el archivo de la planilla.');
        }

        $zip->addFromString('[Content_Types].xml',
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          . '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          . '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          . '<Default Extension="xml" ContentType="application/xml"/>'
          . '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          . '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
          . '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          . '</Types>');

        $zip->addFromString('_rels/.rels',
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          . '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          . '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          . '</Relationships>');

        $zip->addFromString('xl/workbook.xml',
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          . '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
          . ' xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          . '<sheets><sheet name="Conteo" sheetId="1" r:id="rId1"/></sheets></workbook>');

        $zip->addFromString('xl/_rels/workbook.xml.rels',
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          . '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          . '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          . '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          . '</Relationships>');

        /* Estilos: 0 normal bloqueado | 1 titulo | 2 cabecera | 3 EDITABLE
           (desbloqueado, fondo amarillo) | 4 tecnico gris */
        $zip->addFromString('xl/styles.xml',
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          . '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          . '<fonts count="3">'
          . '<font><sz val="11"/><name val="Calibri"/></font>'
          . '<font><b/><sz val="14"/><name val="Calibri"/></font>'
          . '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
          . '</fonts>'
          . '<fills count="4">'
          . '<fill><patternFill patternType="none"/></fill>'
          . '<fill><patternFill patternType="gray125"/></fill>'
          . '<fill><patternFill patternType="solid"><fgColor rgb="FF1F3864"/><bgColor indexed="64"/></patternFill></fill>'
          . '<fill><patternFill patternType="solid"><fgColor rgb="FFFFF2CC"/><bgColor indexed="64"/></patternFill></fill>'
          . '</fills>'
          . '<borders count="2"><border/>'
          . '<border><left style="thin"/><right style="thin"/><top style="thin"/><bottom style="thin"/></border>'
          . '</borders>'
          . '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
          . '<cellXfs count="5">'
          . '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"><protection locked="1"/></xf>'
          . '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
          . '<xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>'
          . '<xf numFmtId="0" fontId="0" fillId="3" borderId="1" xfId="0" applyFill="1" applyBorder="1" applyProtection="1"><protection locked="0"/></xf>'
          . '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>'
          . '</cellXfs>'
          . '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
          . '</styleSheet>');

        /* ---- la hoja ---- */
        $ncols = count($cols);

        /* Anchos. La columna del ID va escondida: es el ancla de la
           importacion y nadie tiene que tocarla, pero si se borra la fila
           entera tampoco pasa nada: esa linea queda sin contar. */
        $xc = '<cols>';
        foreach ($cols as $i => $c) {
            $xc .= '<col min="' . ($i + 1) . '" max="' . ($i + 1) . '" width="' . $c[2] . '" customWidth="1"'
                 . ($c[0] === 'id' ? ' hidden="1"' : '') . '/>';
        }
        $xc .= '</cols>';

        $rows = '';

        /* Fila 1: de que inventario es esta planilla. Si alguien sube la
           planilla equivocada, esto es lo que lo delata. */
        $rows .= '<row r="1" ht="20" customHeight="1">'
               . '<c r="A1" s="1" t="inlineStr"><is><t>' . self::x(
                    'Inventario ' . $cab['numero_inventario'] . '  ·  ' . $cab['deposito']
                    . '  ·  ' . self::fecha_corta($cab['fecha'])) . '</t></is></c>'
               . '</row>';

        /* Fila 2: los titulos. */
        $rows .= '<row r="2" ht="22" customHeight="1">';
        foreach ($cols as $i => $c) {
            $rows .= '<c r="' . self::letra($i) . '2" s="2" t="inlineStr"><is><t>' . self::x($c[1]) . '</t></is></c>';
        }
        $rows .= '</row>';

        /* Fila 3 en adelante: los datos. */
        $fila = 3;
        foreach ($filas as $f) {
            $valores = self::valores_fila($f, $cols);
            $rows .= '<row r="' . $fila . '">';
            foreach ($cols as $i => $c) {
                $ref = self::letra($i) . $fila;
                $val = $valores[$i];
                $s   = $c[3] ? 3 : 4;   // editable (amarillo) o bloqueada

                if ($val === '' || $val === null) {
                    $rows .= '<c r="' . $ref . '" s="' . $s . '"/>';
                } elseif (($c[0] === 'id' || $c[0] === 'codigo' || $c[0] === 'sistema') && is_numeric($val)) {
                    $rows .= '<c r="' . $ref . '" s="' . $s . '"><v>' . $val . '</v></c>';
                } else {
                    $rows .= '<c r="' . $ref . '" s="' . $s . '" t="inlineStr"><is><t>' . self::x($val) . '</t></is></c>';
                }
            }
            $rows .= '</row>';
            $fila++;
        }
        $ultima = $fila - 1;

        /* La columna de la cantidad: solo numeros >= 0. */
        $col_cant = '';
        foreach ($cols as $i => $c) { if ($c[0] === 'cantidad') { $col_cant = self::letra($i); } }

        $validacion = '';
        if ($col_cant !== '' && $ultima >= 3) {
            $validacion = '<dataValidations count="1">'
                . '<dataValidation type="decimal" operator="greaterThanOrEqual" allowBlank="1" showInputMessage="1" showErrorMessage="1"'
                . ' errorTitle="Cantidad" error="Escribí un número mayor o igual a cero. Dejalo vacío si todavía no contaste esta línea."'
                . ' promptTitle="Cantidad contada" prompt="Vacío = no contado. Cero = contado y no hay."'
                . ' sqref="' . $col_cant . '3:' . $col_cant . $ultima . '">'
                . '<formula1>0</formula1></dataValidation></dataValidations>';
        }

        /* >>> EL ORDEN DE ESTOS ELEMENTOS NO ES LIBRE <<<

           OOXML define <worksheet> como una SECUENCIA: los hijos tienen que
           ir en el orden del esquema, no en cualquiera. El orden valido, en
           la parte que se usa aca, es:

               dimension, sheetViews, sheetFormatPr, cols, sheetData,
               sheetProtection, autoFilter, dataValidations

           La primera version tenia dataValidations ANTES de autoFilter.
           Las librerias que leen .xlsx son tolerantes y lo abrian igual
           -por eso paso las pruebas-, pero EXCEL VALIDA ESTRICTO: al
           encontrar un hijo fuera de orden descarta la hoja ENTERA y avisa
           "Parte reemplazada: /xl/worksheets/sheet1.xml parte con error de
           XML". Despues de "reparar", el libro se abre en blanco.

           O sea: la planilla no estaba mal armada por dentro, estaba mal
           ORDENADA. Si algun dia se agrega otro elemento (mergeCells,
           hyperlinks, pageMargins...), hay que meterlo en su lugar de la
           secuencia, no al final. */
        $zip->addFromString('xl/worksheets/sheet1.xml',
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          . '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          . '<dimension ref="A1:' . self::letra($ncols - 1) . max(2, $ultima) . '"/>'
          . '<sheetViews><sheetView tabSelected="1" workbookViewId="0">'
          . '<pane ySplit="2" topLeftCell="A3" activePane="bottomLeft" state="frozen"/>'
          . '</sheetView></sheetViews>'
          . '<sheetFormatPr defaultRowHeight="15"/>'
          . $xc
          . '<sheetData>' . $rows . '</sheetData>'

          /* >>> EN sheetProtection LOS ATRIBUTOS ESTAN INVERTIDOS <<<

             Un "1" NO quiere decir "permitido": quiere decir "esta accion
             esta PROHIBIDA". La primera version ponia
             selectUnlockedCells="1", que prohibe seleccionar las celdas
             DESBLOQUEADAS, o sea justo las amarillas donde hay que escribir.
             Resultado: tocar cualquier celda contestaba "La celda o el
             grafico que intenta cambiar estan en una hoja protegida".

             Como queda ahora:
               selectLockedCells   = 1  -> no se pueden ni seleccionar las
                                           celdas bloqueadas. El cursor salta
                                           SOLO entre las amarillas, asi que
                                           el cartel no aparece nunca y con
                                           Tab se va de cantidad en cantidad.
               selectUnlockedCells = 0  -> las amarillas SI se seleccionan.
               autoFilter          = 0  -> las flechitas de filtro andan.
               formatCells/Columns/Rows = 0 -> se puede ensanchar una columna
                                           si el nombre del producto no entra.

             La proteccion no es seguridad -se saca desde Revisar >
             Desproteger hoja, sin contrasena-: es una guia para que el que
             cuenta caiga siempre en la celda correcta. Para sacarla del
             todo, borrar esta linea entera. */
          . '<sheetProtection sheet="1" objects="1" scenarios="1"'
          . ' selectLockedCells="1" selectUnlockedCells="0"'
          . ' autoFilter="0" formatCells="0" formatColumns="0" formatRows="0"/>'
          . '<autoFilter ref="A2:' . self::letra($ncols - 1) . max(2, $ultima) . '"/>'
          . $validacion
          . '</worksheet>');

        $zip->close();
        $bin = file_get_contents($tmp);
        @unlink($tmp);
        return $bin;
    }

    /* ---------------------------------------------------------------------
       LEER

       Devuelve array de array('id' => int, 'cantidad' => string|null,
       'observacion' => string). Solo las filas cuya primera celda es un
       numero: asi se saltean el titulo, los encabezados y cualquier fila
       suelta que alguien haya agregado abajo.

       Lee .xlsx y .csv. No intenta adivinar el orden de las columnas: usa
       los titulos de la fila de cabecera para ubicar CANTIDAD y OBSERVACION,
       asi la planilla sigue sirviendo si alguien inserta una columna.
       --------------------------------------------------------------------- */
    public static function leer($ruta, $nombre_original) {
        $ext = strtolower(pathinfo($nombre_original, PATHINFO_EXTENSION));

        if ($ext === 'csv' || $ext === 'txt') {
            return self::leer_csv($ruta);
        }
        if (!self::hay_zip()) {
            throw new Exception('Este servidor no puede leer archivos .xlsx (falta la extension zip de PHP). '
                              . 'Guarda la planilla como CSV y subila asi.');
        }
        return self::leer_xlsx($ruta);
    }

    private static function leer_csv($ruta) {
        $fh = fopen($ruta, 'r');
        if (!$fh) { throw new Exception('No se pudo abrir el archivo.'); }

        $matriz = array();
        while (($linea = fgetcsv($fh, 0, ';')) !== false) {
            if ($linea === array(null)) { continue; }
            $matriz[] = $linea;
        }
        fclose($fh);

        /* Si vino separado por comas en vez de punto y coma, casi todas las
           filas tienen una sola celda: se reintenta con coma. */
        $anchos = array_map('count', $matriz);
        if (count($anchos) > 1 && max($anchos) <= 1) {
            $fh = fopen($ruta, 'r');
            $matriz = array();
            while (($linea = fgetcsv($fh, 0, ',')) !== false) { $matriz[] = $linea; }
            fclose($fh);
        }

        return self::filas_de_matriz($matriz);
    }

    private static function leer_xlsx($ruta) {
        $zip = new ZipArchive();
        if ($zip->open($ruta) !== true) {
            throw new Exception('El archivo no se pudo abrir: no parece un Excel valido.');
        }

        /* Los textos compartidos. Excel los usa al guardar; la planilla que
           genera este modulo no, pero el archivo que vuelve del usuario si. */
        $compartidos = array();
        $ss = $zip->getFromName('xl/sharedStrings.xml');
        if ($ss !== false) {
            $xml = @simplexml_load_string($ss);
            if ($xml !== false) {
                foreach ($xml->si as $si) {
                    /* Un texto puede venir partido en varios <r> cuando tiene
                       formato mezclado: hay que pegarlos. */
                    $t = '';
                    if (isset($si->t)) { $t = (string)$si->t; }
                    elseif (isset($si->r)) { foreach ($si->r as $r) { $t .= (string)$r->t; } }
                    $compartidos[] = $t;
                }
            }
        }

        /* La primera hoja. Se busca por nombre fijo y, si no esta, la
           primera worksheet que haya: algunos programas las numeran distinto. */
        $hoja = $zip->getFromName('xl/worksheets/sheet1.xml');
        if ($hoja === false) {
            for ($i = 0; $i < $zip->numFiles; $i++) {
                $n = $zip->getNameIndex($i);
                if (strpos($n, 'xl/worksheets/') === 0 && substr($n, -4) === '.xml') {
                    $hoja = $zip->getFromIndex($i);
                    break;
                }
            }
        }
        $zip->close();

        if ($hoja === false || $hoja === null) {
            throw new Exception('El Excel no tiene ninguna hoja que se pueda leer.');
        }

        $xml = @simplexml_load_string($hoja);
        if ($xml === false) {
            throw new Exception('La hoja del Excel esta danada y no se pudo leer.');
        }

        $matriz = array();
        foreach ($xml->sheetData->row as $row) {
            $fila = array();
            foreach ($row->c as $c) {
                /* La referencia dice en QUE columna esta la celda. Sin esto,
                   una celda vacia corre todas las de la derecha un lugar. */
                $ref = (string)$c['r'];
                $col = 0;
                $letras = preg_replace('/[^A-Z]/', '', strtoupper($ref));
                for ($i = 0; $i < strlen($letras); $i++) {
                    $col = $col * 26 + (ord($letras[$i]) - 64);
                }
                $col = $col > 0 ? $col - 1 : 0;

                $tipo = isset($c['t']) ? (string)$c['t'] : 'n';
                $val  = '';
                if ($tipo === 'inlineStr') {
                    if (isset($c->is->t)) { $val = (string)$c->is->t; }
                    elseif (isset($c->is->r)) { foreach ($c->is->r as $r) { $val .= (string)$r->t; } }
                } elseif ($tipo === 's') {
                    $i = (int)$c->v;
                    $val = isset($compartidos[$i]) ? $compartidos[$i] : '';
                } elseif ($tipo === 'str') {
                    $val = (string)$c->v;
                } else {
                    $val = isset($c->v) ? (string)$c->v : '';
                }
                $fila[$col] = $val;
            }
            if (count($fila)) {
                ksort($fila);
                /* ksort deja los huecos: se rellenan para que los indices
                   sean 0,1,2... y coincidan con las columnas. */
                $max = max(array_keys($fila));
                $plana = array();
                for ($i = 0; $i <= $max; $i++) {
                    $plana[$i] = isset($fila[$i]) ? $fila[$i] : '';
                }
                $matriz[] = $plana;
            }
        }

        return self::filas_de_matriz($matriz);
    }

    /* Ubica las columnas por el titulo y devuelve solo las filas de datos. */
    private static function filas_de_matriz($matriz) {
        $i_id = 0; $i_cant = null; $i_obs = null;

        foreach ($matriz as $fila) {
            $encontrado = false;
            foreach ($fila as $i => $celda) {
                $t = self::normalizar($celda);
                if ($t === 'id')                          { $i_id = $i;  $encontrado = true; }
                if ($t === 'cantidad contada' || $t === 'cantidad') { $i_cant = $i; $encontrado = true; }
                if ($t === 'observacion' || $t === 'observaciones') { $i_obs = $i; }
            }
            if ($encontrado && $i_cant !== null) { break; }
        }

        if ($i_cant === null) {
            throw new Exception('La planilla no tiene la columna "CANTIDAD CONTADA". '
                              . 'Asegurate de subir la misma planilla que bajaste, sin borrarle los encabezados.');
        }

        $filas = array();
        foreach ($matriz as $fila) {
            if (!isset($fila[$i_id])) { continue; }
            $id = trim((string)$fila[$i_id]);
            if ($id === '' || !ctype_digit($id)) { continue; }   // titulo, encabezado o fila suelta

            $cant = isset($fila[$i_cant]) ? trim((string)$fila[$i_cant]) : '';
            $obs  = ($i_obs !== null && isset($fila[$i_obs])) ? trim((string)$fila[$i_obs]) : '';

            $filas[] = array(
                'id'          => (int)$id,
                'cantidad'    => $cant,       // '' = no contado; el controlador decide
                'observacion' => $obs
            );
        }

        return $filas;
    }

    /* "CANTIDAD CONTADA " -> "cantidad contada"; saca acentos. */
    private static function normalizar($s) {
        $s = trim((string)$s);
        if ($s === '') { return ''; }
        if (function_exists('mb_strtolower')) { $s = mb_strtolower($s, 'UTF-8'); }
        else { $s = strtolower($s); }
        $s = strtr($s, array('á'=>'a','é'=>'e','í'=>'i','ó'=>'o','ú'=>'u','ñ'=>'n','ü'=>'u'));
        return preg_replace('/\s+/', ' ', $s);
    }
}
?>
