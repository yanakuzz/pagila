-- Pagila / PostgreSQL

-- 1. Количество фильмов в каждой категории.
SELECT c.name AS category,
       COUNT(fc.film_id) AS film_count
FROM category AS c
LEFT JOIN film_category AS fc ON fc.category_id = c.category_id
GROUP BY c.category_id, c.name
ORDER BY film_count DESC, c.name;

-- 2. Десять актёров, чьи фильмы чаще всего брали напрокат.
SELECT a.actor_id, a.first_name, a.last_name,
       COUNT(*) AS rental_count
FROM actor AS a
JOIN film_actor AS fa ON fa.actor_id = a.actor_id
JOIN inventory AS i ON i.film_id = fa.film_id
JOIN rental AS r ON r.inventory_id = i.inventory_id
GROUP BY a.actor_id, a.first_name, a.last_name
ORDER BY rental_count DESC, a.actor_id
LIMIT 10;

-- 3. Категории с максимальной суммой платежей за прокат.
SELECT c.name AS category,
       SUM(p.amount) AS total_paid
FROM payment AS p
JOIN rental AS r ON r.rental_id = p.rental_id
JOIN inventory AS i ON i.inventory_id = r.inventory_id
JOIN film_category AS fc ON fc.film_id = i.film_id
JOIN category AS c ON c.category_id = fc.category_id
GROUP BY c.category_id, c.name
ORDER BY total_paid DESC
FETCH FIRST 1 ROW WITH TIES;

-- 4. Фильмы, для которых в инвентаре нет ни одной копии.
SELECT f.title
FROM film AS f
WHERE NOT EXISTS (
    SELECT 1
    FROM inventory AS i
    WHERE i.film_id = f.film_id
)
ORDER BY f.title;

-- 5. Первые три места по числу фильмов категории Children.
-- Актёры с одинаковым количеством фильмов делят одно место.
WITH actor_counts AS (
    SELECT fa.actor_id, COUNT(DISTINCT fa.film_id) AS film_count
    FROM film_actor AS fa
    JOIN film_category AS fc ON fc.film_id = fa.film_id
    JOIN category AS c ON c.category_id = fc.category_id
    WHERE c.name = 'Children'
    GROUP BY fa.actor_id
),
ranked AS (
    SELECT actor_id, film_count,
           DENSE_RANK() OVER (ORDER BY film_count DESC) AS place
    FROM actor_counts
)
SELECT r.place, a.actor_id, a.first_name, a.last_name, r.film_count
FROM ranked AS r
JOIN actor AS a ON a.actor_id = r.actor_id
WHERE r.place <= 3
ORDER BY r.place, a.actor_id;

-- 6. Активные и неактивные клиенты по городам, включая города без клиентов.
SELECT ci.city_id, ci.city,
       COUNT(cu.customer_id) FILTER (WHERE cu.active = 1) AS active_customers,
       COUNT(cu.customer_id) FILTER (WHERE cu.active = 0) AS inactive_customers
FROM city AS ci
LEFT JOIN address AS ad ON ad.city_id = ci.city_id
LEFT JOIN customer AS cu ON cu.address_id = ad.address_id
GROUP BY ci.city_id, ci.city
ORDER BY inactive_customers DESC, ci.city, ci.city_id;

-- 7. Категории с наибольшим суммарным временем завершённых прокатов
-- по каждой из двух групп городов. Город может входить в обе группы.
WITH city_groups AS (
    SELECT city_id, 'starts_with_a' AS city_group
    FROM city
    WHERE city ILIKE 'a%'
    UNION ALL
    SELECT city_id, 'contains_hyphen' AS city_group
    FROM city
    WHERE city LIKE '%-%'
),
category_totals AS (
    SELECT cg.city_group, c.name AS category,
           SUM(r.return_date - r.rental_date) AS total_duration
    FROM city_groups AS cg
    JOIN address AS ad ON ad.city_id = cg.city_id
    JOIN customer AS cu ON cu.address_id = ad.address_id
    JOIN rental AS r ON r.customer_id = cu.customer_id
    JOIN inventory AS i ON i.inventory_id = r.inventory_id
    JOIN film_category AS fc ON fc.film_id = i.film_id
    JOIN category AS c ON c.category_id = fc.category_id
    WHERE r.return_date IS NOT NULL
    GROUP BY cg.city_group, c.category_id, c.name
),
ranked AS (
    SELECT city_group, category, total_duration,
           RANK() OVER (PARTITION BY city_group ORDER BY total_duration DESC) AS place
    FROM category_totals
)
SELECT city_group, category,
       ROUND(EXTRACT(EPOCH FROM total_duration) / 3600.0, 2) AS total_rental_hours
FROM ranked
WHERE place = 1
ORDER BY city_group DESC, category;
