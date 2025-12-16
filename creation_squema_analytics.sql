-- =============================================
-- 1. CREACIÓN DEL ESQUEMA
-- =============================================
CREATE SCHEMA IF NOT EXISTS analytics;

-- =============================================
-- 2. DIMENSIÓN TIEMPO (Esencial para Power BI)
-- =============================================
-- Esta tabla la llenaremos una sola vez. Permite filtrar por año, mes, trimestre.
CREATE TABLE analytics.dim_time (
    date_id DATE PRIMARY KEY,
    year INT NOT NULL,
    month INT NOT NULL,
    month_name VARCHAR(20) NOT NULL,
    quarter INT NOT NULL,
    week_of_year INT NOT NULL,
    day_of_week INT NOT NULL,
    day_name VARCHAR(20) NOT NULL
);

-- Función auxiliar para poblar la dimensión tiempo automáticamente (Ej: últimos 5 años y próximos 2)
INSERT INTO analytics.dim_time
SELECT 
    datum AS date_id,
    EXTRACT(YEAR FROM datum) AS year,
    EXTRACT(MONTH FROM datum) AS month,
    TO_CHAR(datum, 'Month') AS month_name,
    EXTRACT(QUARTER FROM datum) AS quarter,
    EXTRACT(WEEK FROM datum) AS week_of_year,
    EXTRACT(ISODOW FROM datum) AS day_of_week,
    TO_CHAR(datum, 'Day') AS day_name
FROM (SELECT '2020-01-01'::DATE + SEQUENCE.DAY AS datum
      FROM GENERATE_SERIES(0, 365*7) AS SEQUENCE(DAY)
      ) DQ
ORDER BY 1;

-- =============================================
-- 3. DIMENSIONES (Vistas Materializadas)
-- =============================================

-- Dimensión Animal: Denormalizamos para tener raza, categoría y lote en un solo lugar
CREATE MATERIALIZED VIEW analytics.dim_animal AS
SELECT 
    a.id AS animal_id,
    a.visual_code,
    a.sex,
    b.name AS breed_name,
    c.name AS category_name,
    a.current_status,
    a.birth_date,
    a.initial_cost,
    -- Calculamos la edad actual en meses
    EXTRACT(YEAR FROM AGE(CURRENT_DATE, a.birth_date)) * 12 + 
    EXTRACT(MONTH FROM AGE(CURRENT_DATE, a.birth_date)) AS age_months
FROM public.animals a
LEFT JOIN public.breeds b ON a.breed_id = b.id
LEFT JOIN public.animal_categories c ON a.category_id = c.id;

CREATE INDEX idx_dim_animal ON analytics.dim_animal(animal_id);


-- Dimensión Lote: Para agrupar costos
CREATE MATERIALIZED VIEW analytics.dim_batch AS
SELECT 
    id AS batch_id,
    name,
    description,
    active
FROM public.batches;

CREATE INDEX idx_dim_batch ON analytics.dim_batch(batch_id);


-- Dimensión Concepto Financiero: Para categorizar si es Gasto o Ingreso en Power BI
CREATE TABLE analytics.dim_financial_concept (
    id SERIAL PRIMARY KEY,
    concept_name VARCHAR(50), -- Ej: Alimentación, Sanidad, Venta Animal, Venta Leche
    category VARCHAR(20) -- 'INGRESO' o 'GASTO'
);

-- Poblamos los conceptos fijos que usaremos
INSERT INTO analytics.dim_financial_concept (concept_name, category) VALUES 
('ALIMENTACION', 'GASTO'),
('SANIDAD', 'GASTO'),
('COMPRA_ANIMAL', 'GASTO'),
('VENTA_ANIMAL', 'INGRESO'),
('OTROS_OPERATIVOS', 'GASTO');

-- =============================================
-- 4. TABLA DE HECHOS UNIFICADA (FACT TABLE)
-- =============================================
-- Aquí unimos Alimentación, Salud y Transacciones Comerciales en una sola tabla vertical.
-- Esto facilita crear medidas DAX simples como: Calculate(Sum(Monto), Category='GASTO')

CREATE MATERIALIZED VIEW analytics.fact_financials AS

    -- 1. COSTOS DE ALIMENTACIÓN
    SELECT 
        fe.supply_date AS date_id,
        fe.farm_id,
        fe.animal_id,
        fe.batch_id,
        (SELECT id FROM analytics.dim_financial_concept WHERE concept_name = 'ALIMENTACION') AS concept_id,
        fe.calculated_total_cost * -1 AS amount, -- Negativo porque es costo
        'Alimentación con ' || p.name AS description
    FROM public.feeding_events fe
    JOIN public.products p ON fe.product_id = p.id

    UNION ALL

    -- 2. COSTOS DE SANIDAD (Insumos aplicados)
    SELECT 
        he.event_date AS date_id,
        he.farm_id,
        he.animal_id,
        he.batch_id,
        (SELECT id FROM analytics.dim_financial_concept WHERE concept_name = 'SANIDAD') AS concept_id,
        hed.calculated_total_cost * -1 AS amount, -- Negativo
        'Aplicación sanitaria: ' || p.name AS description
    FROM public.health_event_details hed
    JOIN public.health_events he ON hed.health_event_id = he.id
    JOIN public.products p ON hed.product_id = p.id

    UNION ALL

    -- 3. TRANSACCIONES COMERCIALES (Compras y Ventas de Animales)
    SELECT 
        ct.transaction_date AS date_id,
        ct.farm_id,
        tad.animal_id,
        NULL::int AS batch_id, -- Las transacciones suelen ser por animal
        CASE 
            WHEN ct.transaction_type = 'SALE' THEN (SELECT id FROM analytics.dim_financial_concept WHERE concept_name = 'VENTA_ANIMAL')
            ELSE (SELECT id FROM analytics.dim_financial_concept WHERE concept_name = 'COMPRA_ANIMAL')
        END AS concept_id,
        
        CASE 
            WHEN ct.transaction_type = 'SALE' THEN tad.final_line_value -- Positivo
            ELSE tad.final_line_value * -1 -- Negativo
        END AS amount,
        
        ct.transaction_type || ' Animal ' || CAST(tad.animal_id AS VARCHAR) AS description
    FROM public.transaction_animal_details tad
    JOIN public.commercial_transactions ct ON tad.transaction_id = ct.id;

-- Índices para mejorar rendimiento de Power BI
CREATE INDEX idx_fact_date ON analytics.fact_financials(date_id);
CREATE INDEX idx_fact_animal ON analytics.fact_financials(animal_id);
CREATE INDEX idx_fact_concept ON analytics.fact_financials(concept_id);


-- =============================================
-- 5. PROCEDIMIENTO DE ACTUALIZACIÓN
-- =============================================
-- Este es el SP que llamarás cada vez que quieras refrescar los datos para tu dashboard
CREATE OR REPLACE PROCEDURE analytics.refresh_dashboard()
LANGUAGE plpgsql
AS $$
BEGIN
    REFRESH MATERIALIZED VIEW analytics.dim_animal;
    REFRESH MATERIALIZED VIEW analytics.dim_batch;
    REFRESH MATERIALIZED VIEW analytics.fact_financials;
END;
$$;