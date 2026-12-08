# -*- coding: utf-8 -*-
"""
GENERADOR DEL MANUAL EN PDF

El contenido esta en manual_contenido.py. Aca solo esta como se ve.

    python3 manual_build.py

Genera Manual_Veterinaria.pdf con portada, indice, encabezado y pie con numero
de pagina.
"""

import re
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.lib.enums import TA_JUSTIFY, TA_CENTER, TA_RIGHT
from reportlab.platypus import (BaseDocTemplate, PageTemplate, Frame, Paragraph,
                                Spacer, Table, TableStyle, PageBreak, KeepTogether,
                                NextPageTemplate)
from reportlab.pdfbase.pdfmetrics import stringWidth

from manual_contenido import CONTENIDO

# ---------------------------------------------------------------------------
# Paleta: sobria y con suficiente contraste para imprimir en blanco y negro.
# ---------------------------------------------------------------------------
TINTA      = colors.HexColor('#111827')
GRIS       = colors.HexColor('#4b5563')
GRIS_CLARO = colors.HexColor('#9ca3af')
LINEA      = colors.HexColor('#d1d5db')
FONDO      = colors.HexColor('#f3f4f6')
AZUL       = colors.HexColor('#1e3a5f')
AVISO_BORDE = colors.HexColor('#b45309')
AVISO_FONDO = colors.HexColor('#fffbeb')
NOTA_BORDE  = colors.HexColor('#1e3a5f')
NOTA_FONDO  = colors.HexColor('#f1f5f9')

ANCHO_UTIL = A4[0] - 45*mm

E = {
 'parte_t': ParagraphStyle('parte_t', fontName='Helvetica-Bold', fontSize=26, leading=30,
                           textColor=AZUL, spaceAfter=8),
 'parte_b': ParagraphStyle('parte_b', fontName='Helvetica', fontSize=11, leading=16,
                           textColor=GRIS, spaceAfter=0),
 'cap':     ParagraphStyle('cap', fontName='Helvetica-Bold', fontSize=16, leading=20,
                           textColor=AZUL, spaceBefore=16, spaceAfter=8),
 'sec':     ParagraphStyle('sec', fontName='Helvetica-Bold', fontSize=11.5, leading=15,
                           textColor=TINTA, spaceBefore=12, spaceAfter=5),
 'p':       ParagraphStyle('p', fontName='Helvetica', fontSize=9.6, leading=14.2,
                           textColor=TINTA, alignment=TA_JUSTIFY, spaceAfter=7),
 'li':      ParagraphStyle('li', fontName='Helvetica', fontSize=9.6, leading=14,
                           textColor=TINTA, alignment=TA_JUSTIFY),
 'code':    ParagraphStyle('code', fontName='Courier', fontSize=8.2, leading=11.4,
                           textColor=TINTA),
 'caja_t':  ParagraphStyle('caja_t', fontName='Helvetica-Bold', fontSize=9.4, leading=12.5,
                           textColor=TINTA, spaceAfter=3),
 'caja_p':  ParagraphStyle('caja_p', fontName='Helvetica', fontSize=9.2, leading=13,
                           textColor=TINTA, alignment=TA_JUSTIFY),
 'th':      ParagraphStyle('th', fontName='Helvetica-Bold', fontSize=8.8, leading=11.8,
                           textColor=colors.white),
 'td':      ParagraphStyle('td', fontName='Helvetica', fontSize=8.8, leading=11.8,
                           textColor=TINTA),
 'idx_p':   ParagraphStyle('idx_p', fontName='Helvetica-Bold', fontSize=11, leading=16,
                           textColor=AZUL, spaceBefore=10, spaceAfter=3),
 'idx_c':   ParagraphStyle('idx_c', fontName='Helvetica', fontSize=9.6, leading=15,
                           textColor=TINTA, leftIndent=10),
 'tapa_t':  ParagraphStyle('tapa_t', fontName='Helvetica-Bold', fontSize=34, leading=39,
                           textColor=AZUL, alignment=TA_CENTER),
 'tapa_s':  ParagraphStyle('tapa_s', fontName='Helvetica', fontSize=14, leading=20,
                           textColor=GRIS, alignment=TA_CENTER),
 'tapa_p':  ParagraphStyle('tapa_p', fontName='Helvetica', fontSize=10, leading=15,
                           textColor=GRIS, alignment=TA_CENTER),
}


def caja(titulo, texto, borde, fondo):
    """Un recuadro con una barra de color a la izquierda."""
    interior = []
    if titulo:
        interior.append(Paragraph(titulo, E['caja_t']))
    interior.append(Paragraph(texto, E['caja_p']))

    t = Table([[ '', interior ]], colWidths=[3.2, ANCHO_UTIL - 3.2])
    t.setStyle(TableStyle([
        ('BACKGROUND', (0,0), (0,0), borde),
        ('BACKGROUND', (1,0), (1,0), fondo),
        ('VALIGN',     (0,0), (-1,-1), 'TOP'),
        ('LEFTPADDING',(1,0), (1,0), 9),
        ('RIGHTPADDING',(1,0),(1,0), 9),
        ('TOPPADDING', (0,0), (-1,-1), 7),
        ('BOTTOMPADDING',(0,0),(-1,-1), 7),
        ('LEFTPADDING',(0,0), (0,0), 0),
        ('RIGHTPADDING',(0,0),(0,0), 0),
    ]))
    return t


def bloque_codigo(texto):
    """Codigo en una caja gris. Cada linea es un parrafo para que los espacios
       de adelante se respeten (Helvetica los colapsa; Courier con &nbsp; no)."""
    filas = []
    for linea in texto.split('\n'):
        seguro = (linea.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;'))
        seguro = seguro.replace(' ', '&nbsp;')
        filas.append([Paragraph(seguro or '&nbsp;', E['code'])])

    t = Table(filas, colWidths=[ANCHO_UTIL])
    t.setStyle(TableStyle([
        ('BACKGROUND',   (0,0), (-1,-1), FONDO),
        ('BOX',          (0,0), (-1,-1), 0.5, LINEA),
        ('LEFTPADDING',  (0,0), (-1,-1), 9),
        ('RIGHTPADDING', (0,0), (-1,-1), 9),
        ('TOPPADDING',   (0,0), (-1,-1), 0.6),
        ('BOTTOMPADDING',(0,0), (-1,-1), 0.6),
        ('TOPPADDING',   (0,0), (0,0), 7),
        ('BOTTOMPADDING',(0,-1), (-1,-1), 7),
    ]))
    return t


def tabla(encabezados, filas, anchos):
    datos = [[Paragraph(h, E['th']) for h in encabezados]]
    for f in filas:
        datos.append([Paragraph(c, E['td']) for c in f])

    # Se reescalan los anchos para que siempre ocupen el ancho util exacto.
    total = float(sum(anchos))
    reales = [a / total * ANCHO_UTIL for a in anchos]

    t = Table(datos, colWidths=reales, repeatRows=1)
    t.setStyle(TableStyle([
        ('BACKGROUND',   (0,0), (-1,0), AZUL),
        ('VALIGN',       (0,0), (-1,-1), 'TOP'),
        ('GRID',         (0,0), (-1,-1), 0.4, LINEA),
        ('LEFTPADDING',  (0,0), (-1,-1), 6),
        ('RIGHTPADDING', (0,0), (-1,-1), 6),
        ('TOPPADDING',   (0,0), (-1,-1), 5),
        ('BOTTOMPADDING',(0,0), (-1,-1), 5),
        ('ROWBACKGROUNDS',(0,1), (-1,-1), [colors.white, colors.HexColor('#fafafa')]),
    ]))
    return t


def lista(items, numerada=False):
    filas = []
    for i, it in enumerate(items):
        vineta = ('%d.' % (i+1)) if numerada else '•'
        filas.append([Paragraph('<font color="#4b5563">%s</font>' % vineta, E['li']),
                      Paragraph(it, E['li'])])

    t = Table(filas, colWidths=[16, ANCHO_UTIL - 16])
    t.setStyle(TableStyle([
        ('VALIGN',       (0,0), (-1,-1), 'TOP'),
        ('LEFTPADDING',  (0,0), (0,-1), 4),
        ('LEFTPADDING',  (1,0), (1,-1), 2),
        ('RIGHTPADDING', (0,0), (-1,-1), 0),
        ('TOPPADDING',   (0,0), (-1,-1), 2),
        ('BOTTOMPADDING',(0,0), (-1,-1), 4),
    ]))
    return t


# ---------------------------------------------------------------------------
# El documento: encabezado y pie propios, y la portada sin ninguno de los dos.
# ---------------------------------------------------------------------------
class Manual(BaseDocTemplate):

    def __init__(self, ruta, **kw):
        BaseDocTemplate.__init__(self, ruta, pagesize=A4,
                                 leftMargin=22.5*mm, rightMargin=22.5*mm,
                                 topMargin=24*mm, bottomMargin=20*mm, **kw)

        marco = Frame(self.leftMargin, self.bottomMargin,
                      self.width, self.height, id='cuerpo')

        self.addPageTemplates([
            PageTemplate(id='portada', frames=[marco]),
            PageTemplate(id='cuerpo', frames=[marco], onPage=self._adorno),
        ])
        self.parte_actual = ''

    def beforeDocument(self):
        """multiBuild corre el documento dos veces —hace falta para que el
           indice tenga los numeros de pagina—, y sin esto la segunda pasada
           arranca con la parte que quedo de la primera: el indice sale con
           'Parte 2' en el encabezado."""
        self.parte_actual = ''

    def _adorno(self, canvas, doc):
        canvas.saveState()

        # Encabezado: el nombre del sistema a la izquierda, la parte a la derecha.
        y = A4[1] - 15*mm
        canvas.setFont('Helvetica', 7.8)
        canvas.setFillColor(GRIS_CLARO)
        canvas.drawString(22.5*mm, y, 'Sistema Veterinaria — Manual')
        if self.parte_actual:
            canvas.drawRightString(A4[0] - 22.5*mm, y, self.parte_actual)
        canvas.setStrokeColor(LINEA)
        canvas.setLineWidth(0.4)
        canvas.line(22.5*mm, y - 3, A4[0] - 22.5*mm, y - 3)

        # Pie: el numero de pagina, centrado.
        canvas.setFont('Helvetica', 8.2)
        canvas.setFillColor(GRIS)
        canvas.drawCentredString(A4[0] / 2.0, 12*mm, str(doc.page))

        canvas.restoreState()

    def afterFlowable(self, flowable):
        """Guarda los titulos para el indice y para el encabezado."""
        if not hasattr(flowable, 'nivel_manual'):
            return
        nivel = flowable.nivel_manual
        texto = flowable.texto_manual

        if nivel == 'parte':
            self.parte_actual = texto
        self.notify('TOCEntry', (0 if nivel == 'parte' else 1, texto, self.page))


def construir(ruta_salida):
    doc = Manual(ruta_salida, title='Sistema Veterinaria — Manual',
                 author='Veterinaria', subject='Manual de usuario y manual tecnico')

    historia = []

    # ---------------- portada ----------------
    historia.append(Spacer(1, 52*mm))
    historia.append(Paragraph('Sistema Veterinaria', E['tapa_t']))
    historia.append(Spacer(1, 6*mm))
    historia.append(Paragraph('Manual del usuario y manual técnico', E['tapa_s']))
    historia.append(Spacer(1, 38*mm))

    linea = Table([['']], colWidths=[60*mm], rowHeights=[1.2])
    linea.setStyle(TableStyle([('BACKGROUND', (0,0), (-1,-1), AZUL)]))
    linea.hAlign = 'CENTER'
    historia.append(linea)

    historia.append(Spacer(1, 10*mm))
    historia.append(Paragraph('Parte 1 &nbsp;—&nbsp; para quien atiende, vende, '
                              'compra y controla el stock', E['tapa_p']))
    historia.append(Paragraph('Parte 2 &nbsp;—&nbsp; para quien toca el código',
                              E['tapa_p']))
    historia.append(Spacer(1, 30*mm))
    historia.append(Paragraph('Setiembre de 2026', E['tapa_p']))

    historia.append(NextPageTemplate('cuerpo'))
    historia.append(PageBreak())

    # ---------------- indice ----------------
    from reportlab.platypus.tableofcontents import TableOfContents
    indice = TableOfContents()
    indice.levelStyles = [
        ParagraphStyle('t0', fontName='Helvetica-Bold', fontSize=11, leading=17,
                       textColor=AZUL, spaceBefore=11),
        ParagraphStyle('t1', fontName='Helvetica', fontSize=9.6, leading=14.5,
                       textColor=TINTA, leftIndent=12),
    ]
    historia.append(Paragraph('Índice', E['cap']))
    historia.append(Spacer(1, 4))
    historia.append(indice)
    historia.append(PageBreak())

    # ---------------- contenido ----------------
    for bloque in CONTENIDO:
        tipo = bloque[0]

        if tipo == 'parte':
            historia.append(PageBreak())
            historia.append(Spacer(1, 26*mm))
            p = Paragraph(bloque[1], E['parte_t'])
            p.nivel_manual = 'parte'
            p.texto_manual = bloque[1]
            historia.append(p)

            barra = Table([['']], colWidths=[46*mm], rowHeights=[1.6])
            barra.setStyle(TableStyle([('BACKGROUND', (0,0), (-1,-1), AZUL)]))
            barra.hAlign = 'LEFT'
            historia.append(barra)
            historia.append(Spacer(1, 7))
            historia.append(Paragraph(bloque[2], E['parte_b']))
            historia.append(PageBreak())

        elif tipo == 'cap':
            p = Paragraph(bloque[1], E['cap'])
            p.nivel_manual = 'cap'
            p.texto_manual = bloque[1]
            historia.append(p)
            historia.append(Spacer(1, 1))

        elif tipo == 'sec':
            historia.append(Paragraph(bloque[1], E['sec']))

        elif tipo == 'p':
            historia.append(Paragraph(bloque[1], E['p']))

        elif tipo == 'bullets':
            historia.append(lista(bloque[1], numerada=False))
            historia.append(Spacer(1, 5))

        elif tipo == 'num':
            historia.append(lista(bloque[1], numerada=True))
            historia.append(Spacer(1, 5))

        elif tipo == 'code':
            historia.append(Spacer(1, 2))
            historia.append(bloque_codigo(bloque[1]))
            historia.append(Spacer(1, 8))

        elif tipo == 'nota':
            historia.append(Spacer(1, 2))
            historia.append(caja(bloque[1], bloque[2], NOTA_BORDE, NOTA_FONDO))
            historia.append(Spacer(1, 8))

        elif tipo == 'aviso':
            historia.append(Spacer(1, 2))
            historia.append(caja(bloque[1], bloque[2], AVISO_BORDE, AVISO_FONDO))
            historia.append(Spacer(1, 8))

        elif tipo == 'tabla':
            historia.append(Spacer(1, 2))
            historia.append(tabla(bloque[1], bloque[2], bloque[3]))
            historia.append(Spacer(1, 9))

        elif tipo == 'salto':
            historia.append(PageBreak())

    # multiBuild: hacen falta dos pasadas para que el indice tenga los numeros.
    doc.multiBuild(historia)


if __name__ == '__main__':
    construir('Manual_Veterinaria.pdf')
    print('listo')
