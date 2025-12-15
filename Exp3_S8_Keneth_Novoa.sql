/* =========================================================
   PRY2205 – SEMANA 8
   CASO 1 – ESTRATEGIA DE SEGURIDAD
   ========================================================= */

------------------------------------------------------------
-- BLOQUE LIMPIEZA 
------------------------------------------------------------
BEGIN
    EXECUTE IMMEDIATE 'DROP USER PRY2205_USER1 CASCADE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP USER PRY2205_USER2 CASCADE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP ROLE PRY2205_ROL_D';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP ROLE PRY2205_ROL_P';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

------------------------------------------------------------
-- BLOQUE ADMIN / SYS / SYSTEM
------------------------------------------------------------

CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

CREATE USER PRY2205_USER1
IDENTIFIED BY User1_Pry2205
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA UNLIMITED ON USERS
ACCOUNT UNLOCK;

CREATE USER PRY2205_USER2
IDENTIFIED BY User2_Pry2205
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA 5M ON USERS
ACCOUNT UNLOCK;

GRANT CREATE SESSION TO PRY2205_USER1;
GRANT CREATE SESSION TO PRY2205_USER2;

GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

ALTER USER PRY2205_USER1 DEFAULT ROLE PRY2205_ROL_D;
ALTER USER PRY2205_USER2 DEFAULT ROLE PRY2205_ROL_P;

------------------------------------------------------------
-- PRIVILEGIOS DEL OWNER (PRY2205_USER1)
------------------------------------------------------------

GRANT CREATE TABLE TO PRY2205_ROL_D;
GRANT CREATE VIEW TO PRY2205_ROL_D;
GRANT CREATE SYNONYM TO PRY2205_ROL_D;
GRANT CREATE PUBLIC SYNONYM TO PRY2205_ROL_D;

------------------------------------------------------------
-- PRIVILEGIOS DEL DESARROLLADOR (PRY2205_USER2)
------------------------------------------------------------

GRANT CREATE SEQUENCE TO PRY2205_ROL_P;
GRANT CREATE TRIGGER TO PRY2205_ROL_P;
GRANT CREATE TABLE TO PRY2205_ROL_P;

------------------------------------------------------------
-- SINONIMOS (con nombres alternativos)
------------------------------------------------------------

-- Ejecutado por PRY2205_USER1
BEGIN
    EXECUTE IMMEDIATE 'DROP SYNONYM s_libro';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE SYNONYM s_libro FOR libro;

------------------------------------------------------------
-- Ejecutado por PRY2205_USER2
------------------------------------------------------------
BEGIN
    EXECUTE IMMEDIATE 'DROP SYNONYM s_libro';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE SYNONYM s_libro FOR PRY2205_USER1.libro;

------------------------------------------------------------
-- FIN CASO 1
------------------------------------------------------------


-------------------------------------------------
-- CASO 2 – CONTROL_STOCK_LIBROS
-------------------------------------------------

-------------------------------------------------
-- Limpieza previa
-------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE control_stock_libros PURGE';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE seq_control_stock';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/

-------------------------------------------------
-- Crear secuencia
-------------------------------------------------
CREATE SEQUENCE seq_control_stock
START WITH 1
INCREMENT BY 1
NOCACHE
NOCYCLE;

-------------------------------------------------
-- Crear tabla usando subconsulta 
-------------------------------------------------
CREATE TABLE control_stock_libros AS
SELECT
    seq_control_stock.NEXTVAL AS id_control,
    t.libroid,
    t.nombre_libro,
    t.total_ejemplares,
    t.en_prestamo,
    t.disponibles,
    t.porcentaje_prestamo,
    t.stock_critico
FROM (
    SELECT
        l.libroid,
        l.nombre_libro,

        COUNT(e.ejemplarid) AS total_ejemplares,

        COUNT(
            CASE
                WHEN p.fecha_entrega IS NULL THEN 1
            END
        ) AS en_prestamo,

        COUNT(e.ejemplarid)
          - COUNT(
                CASE
                    WHEN p.fecha_entrega IS NULL THEN 1
                END
            ) AS disponibles,

        ROUND(
            COUNT(
                CASE
                    WHEN p.fecha_entrega IS NULL THEN 1
                END
            )
            / NULLIF(COUNT(e.ejemplarid), 0) * 100
        , 2) AS porcentaje_prestamo,

        CASE
            WHEN ROUND(
                COUNT(
                    CASE
                        WHEN p.fecha_entrega IS NULL THEN 1
                    END
                )
                / NULLIF(COUNT(e.ejemplarid), 0) * 100
            , 2) >= 50
            THEN 'S'
            ELSE 'N'
        END AS stock_critico

    FROM libro l
    JOIN ejemplar e
      ON e.libroid = l.libroid
    LEFT JOIN prestamo p
      ON p.libroid    = e.libroid
     AND p.ejemplarid = e.ejemplarid

    GROUP BY
        l.libroid,
        l.nombre_libro
) t;

-------------------------------------------------
-- Consulta de validación
-------------------------------------------------
SELECT *
FROM control_stock_libros
ORDER BY id_control;


    -------------------------------------------------
    -- CASO 3 – INFORME MULTAS POR PRESTAMOS ATRASADOS
    -------------------------------------------------
    
    BEGIN
        EXECUTE IMMEDIATE 'DROP VIEW vw_informe_multas';
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
    /
    -------------------------------------------------
    
    CREATE OR REPLACE VIEW vw_informe_multas AS
    SELECT
        p.prestamoid                                            AS id_prestamo,
    
        a.nombre || ' ' || a.apaterno || ' ' || a.amaterno       AS nombre_alumno,
    
        c.descripcion                                           AS nombre_carrera,
    
        l.libroid                                                AS id_libro,
    
        TO_CHAR(l.precio, '$999G999G999')                        AS valor_libro,
    
        p.fecha_termino,
        p.fecha_entrega,
    
        TRUNC(p.fecha_entrega - p.fecha_termino)                AS dias_atraso,
    
        TO_CHAR(
            TRUNC(p.fecha_entrega - p.fecha_termino) * l.precio,
            '$999G999G999'
        ) AS valor_multa,
    
       
        TO_CHAR(NVL(r.porc_rebaja_multa, 0)) || '%'              AS porcentaje_rebaja_multa,
    
        -------------------------------------------------
        -- Valor final con rebaja aplicada
        -------------------------------------------------
        TO_CHAR(
            (TRUNC(p.fecha_entrega - p.fecha_termino) * l.precio)
            -
            (TRUNC(p.fecha_entrega - p.fecha_termino) * l.precio
             * (NVL(r.porc_rebaja_multa, 0) / 100)),
            '$999G999G999'
        ) AS valor_rebajado
    
    FROM prestamo p
    JOIN alumno a
      ON a.alumnoid = p.alumnoid
    JOIN carrera c
      ON c.carreraid = a.carreraid
    JOIN libro l
      ON l.libroid = p.libroid
    LEFT JOIN rebaja_multa r
      ON r.carreraid = c.carreraid
    
    WHERE p.fecha_entrega > p.fecha_termino;
    
    ----------------------------------------------------
    SELECT
    id_prestamo           AS "ID PRESTAMO",
    nombre_alumno         AS "NOMBRE ALUMNO",
    nombre_carrera        AS "CARRERA",
    id_libro              AS "ID LIBRO",
    valor_libro           AS "VALOR LIBRO",
    fecha_termino         AS "FECHA TERMINO",
    fecha_entrega         AS "FECHA ENTREGA",
    dias_atraso           AS "DIAS ATRASO",
    valor_multa           AS "VALOR MULTA",
    porcentaje_rebaja_multa AS "REBAJA %",
    valor_rebajado        AS "VALOR FINAL"
FROM vw_informe_multas
ORDER BY dias_atraso DESC;

