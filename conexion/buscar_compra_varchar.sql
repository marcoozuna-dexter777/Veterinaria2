/* =========================================================================
   buscar_compra: @numero_oc pasa de INT a VARCHAR(20).

   dbo.Compras.numero_oc es VARCHAR(20) y trae valores como 'OC-000022'.
   Con el parametro declarado INT, SQL Server convierte la COLUMNA a int para
   poder comparar y revienta antes de filtrar nada:

     Error de conversion al convertir el valor varchar 'OC-000003'
     al tipo de datos int.

   El cuerpo no cambia: solo la firma.

   El usuario de la aplicacion no tiene permiso de ALTER PROCEDURE -bien que
   asi sea-, por eso esto va por SSMS con una cuenta que si lo tenga.
   ========================================================================= */
USE [Veterinaria]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

ALTER   PROCEDURE [dbo].[buscar_compra](@numero_oc VARCHAR(20))
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.codigo_compras,
           c.fecha,
           c.total_compras,

           c.codprov,                 p.nomprov,
           c.codigo_almacen,          a.nombre_almacen,
           c.codesta,                 e.nomesta,
           c.codigo_tipo_de_monedas,  m.nombre_tipo_de_monedas,
           c.codigo_centro_costo,    cc.nombre_centro_costo,

           c.fecha_alta,
           c.fecha_modificacion,
           c.fecha_baja,
           uc.nomusu AS creado_por,
           um.nomusu AS modificado_por
    FROM dbo.Compras c
    LEFT JOIN dbo.Proveedores     p  ON  p.codprov                = c.codprov
    LEFT JOIN dbo.almacenes       a  ON  a.codigo_almacen         = c.codigo_almacen
    LEFT JOIN dbo.estados         e  ON  e.codesta                = c.codesta
    LEFT JOIN dbo.tipo_de_monedas m  ON  m.codigo_tipo_de_monedas = c.codigo_tipo_de_monedas
    LEFT JOIN dbo.centro_costo   cc  ON cc.codigo_centro_costo    = c.codigo_centro_costo
    LEFT JOIN dbo.Usuarios       uc  ON uc.codusu                 = c.codusu
    LEFT JOIN dbo.Usuarios       um  ON um.codusu                 = c.usuario_modificacion
    WHERE c.numero_oc = @numero_oc;
END;
GO
