-- =============================================
-- 0. SECURITY AND ACCESS
-- =============================================

CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    email VARCHAR(100) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    full_name VARCHAR(150) NOT NULL,
    active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE roles (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE,
    description VARCHAR(200)
);

CREATE TABLE permissions (
    id SERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    description VARCHAR(200)
);

CREATE TABLE role_permissions (
    role_id INT NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
    permission_id INT NOT NULL REFERENCES permissions(id) ON DELETE CASCADE,
    PRIMARY KEY (role_id, permission_id)
);

-- =============================================
-- 1. CONFIGURATION AND GLOBAL CATALOGS
-- =============================================

CREATE TABLE breeds (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE,
    description VARCHAR(200),
    active BOOLEAN DEFAULT TRUE
);

CREATE TABLE animal_categories (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE,
    sex CHAR(1) CHECK (sex IN ('M', 'F')),
    min_age_months INT DEFAULT 0,
    max_age_months INT,
    description VARCHAR(200)
);

-- =============================================
-- 2. ORGANIZATIONAL STRUCTURE (MULTI-FARM)
-- =============================================

CREATE TABLE farms (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    owner VARCHAR(100),
    address VARCHAR(200),
    geographic_location VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    active BOOLEAN DEFAULT TRUE
);

CREATE TABLE user_farm_role (
    id SERIAL PRIMARY KEY,
    user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    role_id INT NOT NULL REFERENCES roles(id),
    CONSTRAINT uk_user_farm UNIQUE (user_id, farm_id)
);

CREATE TABLE third_parties (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    full_name VARCHAR(150) NOT NULL,
    identity_document VARCHAR(20) NOT NULL,
    phone VARCHAR(20),
    email VARCHAR(100),
    is_supplier BOOLEAN DEFAULT FALSE,
    is_customer BOOLEAN DEFAULT FALSE,
    is_employee BOOLEAN DEFAULT FALSE,
    is_veterinarian BOOLEAN DEFAULT FALSE,
    address VARCHAR(200),
    CONSTRAINT uk_third_party_doc_farm UNIQUE (farm_id, identity_document)
);

-- =============================================
-- 3. PHYSICAL AND LOGICAL LOCATION
-- =============================================

CREATE TABLE paddocks (
    id SERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    code VARCHAR(20) NOT NULL,
    name VARCHAR(50) NOT NULL,
    area_hectares NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (area_hectares >= 0),
    gauged_capacity INT,
    grass_type VARCHAR(50),
    current_status VARCHAR(20) DEFAULT 'AVAILABLE' CHECK (current_status IN ('AVAILABLE', 'OCCUPIED', 'RESTING', 'MAINTENANCE')),
    CONSTRAINT uk_paddock_code_farm UNIQUE (farm_id, code)
);

CREATE TABLE batches (
    id SERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    name VARCHAR(50) NOT NULL,
    description VARCHAR(200),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    active BOOLEAN DEFAULT TRUE, 
    CONSTRAINT uk_batch_name_farm UNIQUE (farm_id, name)
);

CREATE INDEX idx_third_parties_farm ON third_parties(farm_id);
CREATE INDEX idx_paddocks_farm ON paddocks(farm_id);
CREATE INDEX idx_batches_farm ON batches(farm_id);

-- =============================================
-- 4. MOVEMENT CATALOG
-- =============================================

CREATE TABLE movement_types (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE, 
    affects_inventory BOOLEAN DEFAULT FALSE,
    inventory_sign INT DEFAULT 0,
    description VARCHAR(200)
);

INSERT INTO movement_types (name, affects_inventory, inventory_sign, description) VALUES
('BIRTH', TRUE, 1, 'Entry by birth on farm'),
('PURCHASE', TRUE, 1, 'Entry by external purchase'),
('SALE', TRUE, -1, 'Exit by sale to third party'),
('DEATH', TRUE, -1, 'Exit by death'),
('BATCH_CHANGE', FALSE, 0, 'Logical group relocation'),
('PADDOCK_CHANGE', FALSE, 0, 'Physical paddock transfer'),
('SELF_CONSUMPTION', TRUE, -1, 'Exit for internal consumption'),
('INVENTORY_ADJUSTMENT', TRUE, 0, 'Manual stock correction');

-- =============================================
-- 5. ANIMAL RECORD (MASTER)
-- =============================================

CREATE TABLE animals (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    
    visual_code VARCHAR(20) NOT NULL,
    electronic_code VARCHAR(50), 
    name VARCHAR(100), 
    
    birth_date DATE NOT NULL,
    sex CHAR(1) NOT NULL CHECK (sex IN ('M', 'F')),
    breed_id INT REFERENCES breeds(id),
    color VARCHAR(30),
    
    mother_id BIGINT REFERENCES animals(id), 
    father_id BIGINT REFERENCES animals(id), 
    external_mother VARCHAR(50), 
    external_father VARCHAR(50), 
    
    batch_id INT REFERENCES batches(id),
    paddock_id INT REFERENCES paddocks(id),
    category_id INT REFERENCES animal_categories(id), 
    
    current_status VARCHAR(20) DEFAULT 'ACTIVE' CHECK (current_status IN ('ACTIVE', 'SOLD', 'DEAD', 'CONSUMED')),
    purpose VARCHAR(20) DEFAULT 'MEAT' CHECK (purpose IN ('MEAT', 'MILK', 'DUAL_PURPOSE', 'BREEDING')),
    
    origin VARCHAR(20) CHECK (origin IN ('BIRTH', 'PURCHASE')),
    entry_date DATE DEFAULT CURRENT_DATE, 
    initial_cost NUMERIC(12, 2) DEFAULT 0, 
    
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    CONSTRAINT uk_animal_code_farm UNIQUE (farm_id, visual_code)
);

-- =============================================
-- 6. TRACEABILITY (MOVEMENT HISTORY)
-- =============================================

CREATE TABLE animal_movements (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    animal_id BIGINT NOT NULL REFERENCES animals(id) ON DELETE CASCADE,
    movement_type_id INT NOT NULL REFERENCES movement_types(id),
    
    movement_date DATE NOT NULL DEFAULT CURRENT_DATE,
    
    previous_batch_id INT REFERENCES batches(id),
    new_batch_id INT REFERENCES batches(id),
    previous_paddock_id INT REFERENCES paddocks(id),
    new_paddock_id INT REFERENCES paddocks(id),
    
    third_party_id BIGINT REFERENCES third_parties(id), 
    transaction_value NUMERIC(12, 2) DEFAULT 0, 
    weight_at_movement NUMERIC(6, 2), 
    
    observations TEXT,
    registered_by INT REFERENCES users(id)
);

CREATE INDEX idx_animals_farm_status ON animals(farm_id, current_status);
CREATE INDEX idx_animals_batch ON animals(batch_id);
CREATE INDEX idx_animals_paddock ON animals(paddock_id);
CREATE INDEX idx_animal_movements_date ON animal_movements(animal_id, movement_date);
CREATE INDEX idx_animals_birth_category ON animals(birth_date, category_id) WHERE current_status = 'ACTIVE';

-- =============================================
-- 7. SUPPLIES AND PRODUCTS
-- =============================================

CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    category VARCHAR(50) CHECK (category IN ('FEED', 'MEDICINE', 'TOOL', 'OTHER')),
    unit_of_measure VARCHAR(20) NOT NULL, 
    
    current_quantity NUMERIC(12, 2) DEFAULT 0,
    average_cost NUMERIC(12, 2) DEFAULT 0, 
    minimum_stock NUMERIC(12, 2) DEFAULT 0, 
    
    active BOOLEAN DEFAULT TRUE,
    CONSTRAINT uk_product_name_farm UNIQUE (farm_id, name)
);

CREATE INDEX idx_products_minimum_stock ON products(id, current_quantity, minimum_stock);

-- =============================================
-- 8. DIET DEFINITION (Planning)
-- =============================================

CREATE TABLE diets (
    id SERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    description VARCHAR(255),
    objective VARCHAR(100), 
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE diet_details (
    id SERIAL PRIMARY KEY,
    diet_id INT NOT NULL REFERENCES diets(id) ON DELETE CASCADE,
    product_id INT NOT NULL REFERENCES products(id), 
    quantity_per_animal NUMERIC(10, 3) NOT NULL, 
    frequency VARCHAR(20) DEFAULT 'DAILY', 
    
    CONSTRAINT uk_diet_product UNIQUE (diet_id, product_id)
);

-- =============================================
-- 9. FEEDING EXECUTION (Costs)
-- =============================================

CREATE TABLE feeding_events (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    
    supply_date DATE NOT NULL DEFAULT CURRENT_DATE,
    
    diet_id INT REFERENCES diets(id),
    batch_id INT REFERENCES batches(id), 
    animal_id BIGINT REFERENCES animals(id), 
    
    product_id INT NOT NULL REFERENCES products(id),
    
    total_quantity NUMERIC(12, 2) NOT NULL, 
    animals_fed_count INT NOT NULL, 
    
    unit_cost_at_moment NUMERIC(12, 2) NOT NULL,
    calculated_total_cost NUMERIC(12, 2),
    
    observations TEXT,
    registered_by INT REFERENCES users(id),
    
    CONSTRAINT check_feeding_destination CHECK (batch_id IS NOT NULL OR animal_id IS NOT NULL)
);

CREATE INDEX idx_feeding_events_farm_date ON feeding_events(farm_id, supply_date);
CREATE INDEX idx_feeding_events_batch ON feeding_events(batch_id);

-- =============================================
-- 10. REPRODUCTIVE EVENTS
-- =============================================

CREATE TABLE reproduction_events (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    animal_id BIGINT NOT NULL REFERENCES animals(id) ON DELETE CASCADE,
    
    event_date DATE NOT NULL DEFAULT CURRENT_DATE,
    
    event_type VARCHAR(30) NOT NULL CHECK (event_type IN (
        'HEAT', 'SERVICE', 'PALPATION', 'DRYING', 'ABORTION'
    )),
    
    service_type VARCHAR(20) CHECK (service_type IN ('NATURAL_MATING', 'AI', 'TAI', 'EMBRYO_TRANSFER')),
    reproducer_id BIGINT REFERENCES animals(id), 
    external_reproducer VARCHAR(50), 
    
    diagnosis_result VARCHAR(20) CHECK (diagnosis_result IN ('PREGNANT', 'EMPTY', 'DOUBTFUL')),
    estimated_gestation_days INT, 
    
    event_cost NUMERIC(10, 2) DEFAULT 0, 
    observations TEXT,
    registered_by INT REFERENCES users(id),
    
    probable_calving_date DATE
);

-- =============================================
-- 11. CALVINGS (Births)
-- =============================================

CREATE TABLE calvings (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    mother_id BIGINT NOT NULL REFERENCES animals(id), 
    
    calving_date DATE NOT NULL DEFAULT CURRENT_DATE,
    
    calving_type VARCHAR(20) DEFAULT 'NORMAL' CHECK (calving_type IN ('NORMAL', 'DYSTOCIC', 'CESAREAN', 'ABORTED')),
    number_of_calves INT DEFAULT 1, 
    
    body_condition NUMERIC(3, 1), 
    placenta_retention BOOLEAN DEFAULT FALSE,
    
    observations TEXT,
    registered_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE calving_calves (
    calving_id BIGINT NOT NULL REFERENCES calvings(id) ON DELETE CASCADE,
    calf_id BIGINT NOT NULL REFERENCES animals(id) ON DELETE CASCADE, 
    
    birth_weight NUMERIC(5, 2), 
    birth_status VARCHAR(20) DEFAULT 'ALIVE' CHECK (birth_status IN ('ALIVE', 'DEAD_AT_BIRTH', 'STILLBORN')),
    
    PRIMARY KEY (calving_id, calf_id)
);

CREATE INDEX idx_reproduction_animal_date ON reproduction_events(animal_id, event_date);
CREATE INDEX idx_reproduction_diagnosis ON reproduction_events(farm_id, diagnosis_result);
CREATE INDEX idx_calvings_date ON calvings(farm_id, calving_date);

-- =============================================
-- 12. MEAT PRODUCTION (Weighings)
-- =============================================

CREATE TABLE weighings (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    animal_id BIGINT NOT NULL REFERENCES animals(id) ON DELETE CASCADE,
    
    weighing_date DATE NOT NULL DEFAULT CURRENT_DATE,
    weight_kg NUMERIC(6, 2) NOT NULL CHECK (weight_kg > 0),
    
    previous_weighing_date DATE, 
    previous_weight NUMERIC(6, 2),
    daily_weight_gain NUMERIC(5, 3),
    
    observations VARCHAR(200),
    registered_by INT REFERENCES users(id),
    
    CONSTRAINT uk_weighing_day UNIQUE (animal_id, weighing_date)
);

-- =============================================
-- 13. MILK PRODUCTION
-- =============================================

CREATE TABLE milk_production (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    
    milking_date DATE NOT NULL DEFAULT CURRENT_DATE,
    shift VARCHAR(10) DEFAULT 'AM' CHECK (shift IN ('AM', 'PM', 'SINGLE')), 
    
    animal_id BIGINT REFERENCES animals(id),
    batch_id INT REFERENCES batches(id), 
    
    liters_quantity NUMERIC(6, 2) NOT NULL CHECK (liters_quantity >= 0),
    
    fat_percentage NUMERIC(4, 2),
    protein_percentage NUMERIC(4, 2),
    somatic_cells INT, 
    
    observations VARCHAR(200),
    
    CONSTRAINT check_milk_origin CHECK (
        (animal_id IS NOT NULL AND batch_id IS NULL) OR 
        (animal_id IS NULL AND batch_id IS NOT NULL) OR
        (animal_id IS NULL AND batch_id IS NULL)
    )
);

CREATE INDEX idx_weighings_animal ON weighings(animal_id, weighing_date DESC);
CREATE INDEX idx_milk_date ON milk_production(farm_id, milking_date);
CREATE INDEX idx_milk_animal ON milk_production(animal_id);

-- =============================================
-- 14. DISEASE CATALOG
-- =============================================

CREATE TABLE diseases (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE, 
    type VARCHAR(50), 
    description VARCHAR(200)
);

-- =============================================
-- 15. HEALTH RECORD
-- =============================================

CREATE TABLE health_events (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    
    event_date DATE NOT NULL DEFAULT CURRENT_DATE,
    
    event_type VARCHAR(30) NOT NULL CHECK (event_type IN (
        'VACCINATION', 'DEWORMING', 'TREATMENT', 'LAB_TEST'
    )),
    
    batch_id INT REFERENCES batches(id), 
    animal_id BIGINT REFERENCES animals(id), 
    
    disease_diagnosis_id INT REFERENCES diseases(id), 
    professional_id BIGINT REFERENCES third_parties(id), 
    
    service_cost NUMERIC(10, 2) DEFAULT 0,
    observations TEXT, 
    
    CONSTRAINT check_health_destination CHECK (batch_id IS NOT NULL OR animal_id IS NOT NULL)
);

-- =============================================
-- 16. APPLIED SUPPLIES
-- =============================================

CREATE TABLE health_event_details (
    id BIGSERIAL PRIMARY KEY,
    health_event_id BIGINT NOT NULL REFERENCES health_events(id) ON DELETE CASCADE,
    product_id INT NOT NULL REFERENCES products(id), 
    
    dose_per_animal NUMERIC(8, 3) NOT NULL, 
    total_quantity_deducted NUMERIC(10, 2) NOT NULL, 
    
    unit_cost_at_moment NUMERIC(12, 2) NOT NULL,
    calculated_total_cost NUMERIC(12, 2),
    
    administration_route VARCHAR(20) CHECK (administration_route IN ('SUBCUTANEOUS', 'INTRAMUSCULAR', 'INTRAVENOUS', 'ORAL', 'TOPICAL'))
);


-- =============================================
-- 17. HEALTH ALERTS (Quarantines)
-- =============================================

CREATE TABLE withdrawal_periods (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    animal_id BIGINT NOT NULL REFERENCES animals(id) ON DELETE CASCADE,
    
    start_date DATE NOT NULL,
    withdrawal_days INT NOT NULL,
    end_date DATE,
    
    product_type VARCHAR(20) CHECK (product_type IN ('MILK', 'MEAT', 'BOTH')),
    reason VARCHAR(100), 
    active BOOLEAN DEFAULT TRUE 
);


CREATE INDEX idx_health_date ON health_events(farm_id, event_date);
CREATE INDEX idx_withdrawals_date ON withdrawal_periods(animal_id, end_date);

-- =============================================
-- 18. INVENTORY KARDEX
-- =============================================

CREATE TABLE inventory_movements (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    product_id INT NOT NULL REFERENCES products(id),
    
    movement_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    movement_type VARCHAR(10) NOT NULL CHECK (movement_type IN ('ENTRY', 'EXIT')),
    
    concept VARCHAR(30) NOT NULL CHECK (concept IN (
        'PURCHASE', 'SALE', 'FEED_CONSUMPTION', 'HEALTH_CONSUMPTION', 
        'INVENTORY_ADJUSTMENT', 'RETURN', 'EXPIRATION'
    )),
    
    quantity NUMERIC(12, 2) NOT NULL CHECK (quantity > 0),
    
    transaction_unit_cost NUMERIC(12, 2) NOT NULL,
    transaction_total_cost NUMERIC(12, 2),
    
    subsequent_quantity_balance NUMERIC(12, 2), 
    subsequent_average_cost NUMERIC(12, 2),
    
    third_party_id BIGINT REFERENCES third_parties(id), 
    reference_document VARCHAR(50), 
    observations VARCHAR(255),
    registered_by INT REFERENCES users(id)
);

CREATE INDEX idx_kardex_product_date ON inventory_movements(product_id, movement_date DESC);
CREATE INDEX idx_kardex_concept ON inventory_movements(farm_id, concept);

-- =============================================
-- 19. INVOICE HEADER / TRANSACTION
-- =============================================

CREATE TABLE commercial_transactions (
    id BIGSERIAL PRIMARY KEY,
    farm_id INT NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
    third_party_id BIGINT REFERENCES third_parties(id), 
    
    transaction_type VARCHAR(10) NOT NULL CHECK (transaction_type IN ('PURCHASE', 'SALE')),
    
    transaction_date DATE NOT NULL DEFAULT CURRENT_DATE,
    invoice_number VARCHAR(50), 
    
    subtotal NUMERIC(12, 2) NOT NULL DEFAULT 0,
    taxes NUMERIC(12, 2) DEFAULT 0,
    discounts NUMERIC(12, 2) DEFAULT 0,
    net_total NUMERIC(12, 2),
    
    payment_status VARCHAR(20) DEFAULT 'PENDING' CHECK (payment_status IN ('PENDING', 'PARTIAL', 'PAID', 'CANCELLED')),
    
    observations TEXT,
    registered_by INT REFERENCES users(id),
    registered_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);


-- =============================================
-- 20. PRODUCT DETAIL
-- =============================================

CREATE TABLE transaction_product_details (
    id BIGSERIAL PRIMARY KEY,
    transaction_id BIGINT NOT NULL REFERENCES commercial_transactions(id) ON DELETE CASCADE,
    product_id INT NOT NULL REFERENCES products(id),
    
    quantity NUMERIC(12, 2) NOT NULL,
    unit_price NUMERIC(12, 2) NOT NULL,
    line_subtotal NUMERIC(12, 2),
    
    inventory_movement_id BIGINT REFERENCES inventory_movements(id) 
);
-- =============================================
-- 21. ANIMAL DETAIL (Livestock)
-- =============================================

CREATE TABLE transaction_animal_details (
    id BIGSERIAL PRIMARY KEY,
    transaction_id BIGINT NOT NULL REFERENCES commercial_transactions(id) ON DELETE CASCADE,
    animal_id BIGINT NOT NULL REFERENCES animals(id),
    
    price_per_kilo NUMERIC(10, 2), 
    weight_at_negotiation NUMERIC(6, 2), 
    
    base_head_price NUMERIC(12, 2) NOT NULL,
    
    commission_cost NUMERIC(12, 2) DEFAULT 0,
    transport_cost NUMERIC(12, 2) DEFAULT 0,
    final_line_value NUMERIC(12, 2),

    animal_movement_id BIGINT REFERENCES animal_movements(id)
);


CREATE INDEX idx_transactions_date ON commercial_transactions(farm_id, transaction_date);
CREATE INDEX idx_transactions_third_party ON commercial_transactions(third_party_id);



-- =============================================
-- USEFUL VIEWS
-- =============================================

CREATE OR REPLACE VIEW v_low_stock_alerts AS
SELECT 
    p.id,
    p.farm_id,
    f.name AS farm,
    p.name AS product,
    p.category,
    p.current_quantity,
    p.minimum_stock,
    p.minimum_stock - p.current_quantity AS deficit,
    CASE 
        WHEN p.current_quantity <= 0 THEN 'CRITICAL - NO STOCK'
        WHEN p.current_quantity < p.minimum_stock * 0.5 THEN 'URGENT'
        ELSE 'LOW'
    END AS alert_level
FROM products p
JOIN farms f ON p.farm_id = f.id
WHERE p.current_quantity <= p.minimum_stock
  AND p.active = TRUE
ORDER BY p.current_quantity ASC, p.farm_id;
