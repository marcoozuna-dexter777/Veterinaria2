<?php
/* ============================================================
   PIE DEL PANEL "THEME CUSTOMIZER" - YA NO QUEDA NADA

   OJO CON EL NOMBRE DEL ARCHIVO: esto NUNCA fue el pie de la pagina. Era el
   pie del panel lateral de configuracion del tema, el que se abria con el
   engranaje. Por eso lo incluyen las 49 pantallas.

   Historia de lo que hubo aca:

     - un boton "Buy Now" que llevaba a la pagina de compra de Velzon -la
       plantilla sobre la que esta armado el sistema- con el enlace de
       afiliado del vendedor. No compraba nada de la veterinaria: le vendia
       la plantilla a quien lo apretara. Sacado el 2026-11-07;

     - un boton "Reset" que devolvia el tema a como estaba. Se habia dejado
       porque hacia algo util. Sacado el 2026-12-07, junto con el panel
       entero: sin panel, ese boton quedaba suelto al pie de TODAS las
       pantallas -las 44 viejas y tambien las nuevas, que tambien incluyen
       este archivo- como un "Reset" sin contexto que no se sabia que
       reseteaba.

   EL ARCHIVO SE DEJA, VACIO Y A PROPOSITO. Lo piden 49 require_once; si
   desapareciera, PHP abortaria cada pantalla con un fatal. Borrarlo es un
   trabajo aparte: hay que sacar las 49 lineas que lo incluyen, y eso se hace
   mirando, no de pasada.

   ESTE COMENTARIO VA EN PHP Y NO EN HTML A PROPOSITO: un comentario HTML
   viaja al navegador, asi que lo que se acaba de sacar seguiria estando en el
   codigo fuente de las 49 pantallas. En PHP no sale de la maquina.
   ============================================================ */
