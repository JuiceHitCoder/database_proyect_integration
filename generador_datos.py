import random
from faker import Faker
from datetime import datetime, timedelta

# Configuración
fake = Faker('es_CO') 
NUM_ANIMALS = 50
NUM_DAYS_HISTORY = 180 
OUTPUT_FILE = 'datos_finca.sql'

# ID Fijo para la simulación
farm_id = 1
products = [] 
batches = []
animals = []

def generate_sql():
    sql_statements = []
    
    # --- CABECERA ---
    sql_statements.append("-- LIMPIEZA TOTAL (Para garantizar IDs correctos)")
    # El orden es IMPORTANTE para evitar errores de Foreign Keys
    sql_statements.append("DELETE FROM public.transaction_animal_details;")
    sql_statements.append("DELETE FROM public.commercial_transactions;")
    sql_statements.append("DELETE FROM public.feeding_events;")
    sql_statements.append("DELETE FROM public.health_event_details;")
    sql_statements.append("DELETE FROM public.health_events;")
    sql_statements.append("DELETE FROM public.animal_movements;")
    
    # Primero borramos los animales para liberar las dependencias
    sql_statements.append("DELETE FROM public.animals;") 
    
    # Ahora sí podemos limpiar los catálogos para recrearlos con IDs fijos
    sql_statements.append("DELETE FROM public.batches;")
    sql_statements.append("DELETE FROM public.products;")
    sql_statements.append("DELETE FROM public.breeds;")          # <--- NUEVO: Limpiamos razas
    sql_statements.append("DELETE FROM public.animal_categories;")# <--- NUEVO: Limpiamos categorías
    
    
    # 1. FINCA
    sql_statements.append("\n-- 1. FINCA")
    sql_statements.append(f"INSERT INTO public.farms (id, name, owner, geographic_location) VALUES ({farm_id}, 'Hacienda La Esperanza (Analytics)', '{fake.name()}', 'Antioquia') ON CONFLICT (id) DO NOTHING;")
    sql_statements.append("SELECT setval('farms_id_seq', (SELECT MAX(id) FROM farms));")

    # 2. PRODUCTOS (Con Stock Masivo)
    prod_data = [
        (1, 'Concentrado Lechero 18%', 'KG', 2500.00),
        (2, 'Sal Mineralizada', 'KG', 1800.00),
        (3, 'Vacuna Aftosa', 'DOSIS', 15000.00),
        (4, 'Antibiótico Genérico', 'ML', 500.00),
        (5, 'Suplemento Proteico', 'KG', 3200.00)
    ]
    
    sql_statements.append("\n-- 2. PRODUCTOS")
    sql_statements.append("INSERT INTO public.products (id, name, category, unit_of_measure, average_cost, current_quantity, farm_id) VALUES")
    values = []
    for p in prod_data:
        products.append(p)
        values.append(f"({p[0]}, '{p[1]}', 'FEED', '{p[2]}', {p[3]}, 500000, {farm_id})")
    sql_statements.append(",\n".join(values) + " ON CONFLICT (id) DO NOTHING;") 
    sql_statements.append("SELECT setval('products_id_seq', (SELECT MAX(id) FROM products));")

    # 3. LOTES
    batch_names = ['Lote Ordeño', 'Lote Horro', 'Lote Novillas', 'Lote Ceba']
    sql_statements.append("\n-- 3. LOTES")
    sql_statements.append("INSERT INTO public.batches (id, farm_id, name, description) VALUES")
    b_values = []
    for i, name in enumerate(batch_names, 1):
        batches.append(i) 
        # Forzamos el ID también en los lotes
        b_values.append(f"({i}, {farm_id}, '{name}', 'Lote generado automáticamente')")
    sql_statements.append(",\n".join(b_values) + " ON CONFLICT (id) DO NOTHING;")
    sql_statements.append("SELECT setval('batches_id_seq', (SELECT MAX(id) FROM batches));")

    # 4. RAZAS Y CATEGORIAS (Con IDs explícitos)
    sql_statements.append("\n-- 4. RAZAS Y CATEGORIAS (IDs Forzados)")
    # IDs explícitos: 1, 2, 3
    sql_statements.append("INSERT INTO public.breeds (id, name) VALUES (1, 'Holstein'), (2, 'Brahman'), (3, 'Gyr') ON CONFLICT (id) DO NOTHING;")
    sql_statements.append("SELECT setval('breeds_id_seq', (SELECT MAX(id) FROM breeds));")
    
    sql_statements.append("INSERT INTO public.animal_categories (id, name, sex) VALUES (1, 'Vaca Producción', 'F'), (2, 'Novilla', 'F'), (3, 'Ternero', 'M') ON CONFLICT (id) DO NOTHING;")
    sql_statements.append("SELECT setval('animal_categories_id_seq', (SELECT MAX(id) FROM animal_categories));")

    # 5. ANIMALES
    sql_statements.append("\n-- 5. ANIMALES")
    sql_statements.append("INSERT INTO public.animals (farm_id, visual_code, name, birth_date, sex, initial_cost, batch_id, breed_id, category_id, current_status) VALUES")
    
    animal_values = []
    for i in range(1, NUM_ANIMALS + 1):
        birth_date = fake.date_between(start_date='-5y', end_date='-1y')
        initial_cost = random.randint(1000000, 3000000)
        batch = random.choice([1, 2, 3, 4]) 
        breed = random.randint(1, 3)     # Ahora seguro existen los IDs 1, 2, 3
        category = random.randint(1, 3)  # Ahora seguro existen los IDs 1, 2, 3
        sex = 'F' if category != 3 else 'M'
        
        animals.append(i) 
        animal_values.append(f"({farm_id}, 'V-{i:03d}', '{fake.first_name()}', '{birth_date}', '{sex}', {initial_cost}, {batch}, {breed}, {category}, 'ACTIVE')")
    
    sql_statements.append(",\n".join(animal_values) + ";")

    # 6. GASTOS ALIMENTACIÓN
    sql_statements.append("\n-- 6. EVENTOS DE ALIMENTACIÓN")
    start_date = datetime.now() - timedelta(days=NUM_DAYS_HISTORY)
    feed_values = []
    
    for day_offset in range(0, NUM_DAYS_HISTORY, 2): 
        current_date = start_date + timedelta(days=day_offset)
        date_str = current_date.strftime('%Y-%m-%d')
        todays_batches = random.sample([1, 2, 3, 4], 2)
        
        for b_id in todays_batches:
            prod = products[0] 
            quantity = random.randint(20, 100) 
            total_cost = quantity * prod[3]
            feed_values.append(f"({farm_id}, '{date_str}', {b_id}, {prod[0]}, {quantity}, 10, {prod[3]}, {total_cost})")
            
    sql_statements.append("INSERT INTO public.feeding_events (farm_id, supply_date, batch_id, product_id, total_quantity, animals_fed_count, unit_cost_at_moment, calculated_total_cost) VALUES")
    sql_statements.append(",\n".join(feed_values) + ";")

    # 7. VENTAS
    sql_statements.append("\n-- 7. VENTAS (INGRESOS)")
    animals_to_sell = random.sample(animals, 5)
    sales_block = []
    for animal_id in animals_to_sell:
        sale_date = fake.date_between(start_date='-3m', end_date='today')
        price = random.randint(3000000, 5000000)
        
        sales_block.append(f"""
        WITH new_sale AS (
            INSERT INTO commercial_transactions (farm_id, transaction_type, transaction_date, net_total, payment_status)
            VALUES ({farm_id}, 'SALE', '{sale_date}', {price}, 'PAID')
            RETURNING id
        )
        INSERT INTO transaction_animal_details (transaction_id, animal_id, base_head_price, final_line_value)
        SELECT id, (SELECT id FROM animals WHERE visual_code = 'V-{animal_id:03d}' LIMIT 1), {price}, {price} FROM new_sale;
        
        UPDATE animals SET current_status = 'SOLD' WHERE visual_code = 'V-{animal_id:03d}';
        """)
        
    sql_statements.extend(sales_block)

    # REFRESCAR
    sql_statements.append("\n-- 8. REFRESCAR VISTAS")
    sql_statements.append("CALL analytics.refresh_dashboard();")

    return "\n".join(sql_statements)

if __name__ == "__main__":
    sql_content = generate_sql()
    with open(OUTPUT_FILE, 'w', encoding='utf-8') as f:
        f.write(sql_content)
    print(f"Archivo generado. IDs de razas y categorias forzados.")