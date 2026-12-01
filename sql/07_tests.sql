SET NAMES utf8mb4;
USE flow;

-- Test 1 : nombre de lignes dans chaque table
SELECT (SELECT COUNT(*) FROM UTILISATEUR) AS utilisateurs,
       (SELECT COUNT(*) FROM COMPTE) AS comptes,
       (SELECT COUNT(*) FROM TRANSACTIONS) AS transactions,
       (SELECT COUNT(*) FROM Classer_depense) AS repartitions,
       (SELECT COUNT(*) FROM mv_tableau_bord) AS lignes_vue_materialisee;


-- Test 2 : aucun compte à découvert (résultat vide attendu)
SELECT c.id_compte, c.nom,
       c.montant_initial
       + SUM(CASE WHEN t.type = 'REVENU' THEN t.montant ELSE 0 END)
       - SUM(CASE WHEN t.type = 'DEPENSE' THEN t.montant ELSE 0 END) AS solde
FROM COMPTE c
JOIN TRANSACTIONS t ON t.id_compte = c.id_compte
GROUP BY c.id_compte, c.nom, c.montant_initial
HAVING solde < 0;


-- Test 3 : comptes d'Alex et leur solde
SET @id_utilisateur = 1;

SELECT id_compte, nom, type, calculer_solde_compte(id_compte) AS solde
FROM v_mes_comptes;

SELECT calculer_solde_compte(1) AS solde_compte_courant, 5484.02 AS solde_attendu;


-- Test 4 : chaque utilisateur ne voit que ses comptes
SET @id_utilisateur = 2;
SELECT 'camille' AS connecte, id_compte, nom FROM v_mes_comptes;

SET @id_utilisateur = 5;
SELECT 'hugo' AS connecte, id_compte, nom FROM v_mes_comptes;

SET @id_utilisateur = NULL;
SELECT 'personne' AS connecte, COUNT(*) AS comptes_visibles FROM v_mes_comptes;


-- Test 5 : recherches dans les opérations d'Alex
SET @id_utilisateur = 1;

SELECT date_transaction, nom, type, montant
FROM v_mes_transactions
WHERE id_compte = 1
ORDER BY date_transaction DESC, id_transaction DESC
LIMIT 5;

SELECT nom, date_transaction, montant
FROM v_mes_transactions
WHERE type = 'DEPENSE'
ORDER BY montant DESC
LIMIT 1;

SELECT COUNT(*) AS nb_restaurants, SUM(montant) AS total_restaurants
FROM v_mes_transactions
WHERE nom LIKE '%restaurant%';

SELECT s.nom AS source, SUM(t.montant) AS total_revenus
FROM v_mes_transactions t
JOIN SOURCE s ON s.id_source = t.id_source
WHERE t.type = 'REVENU'
GROUP BY s.nom
ORDER BY total_revenus DESC;

SELECT t.id_transaction, t.nom, t.montant,
       COALESCE(SUM(r.montant_affecte), 0) AS montant_reparti
FROM v_mes_transactions t
LEFT JOIN v_mes_repartitions r ON r.id_transaction = t.id_transaction
WHERE t.type = 'DEPENSE'
GROUP BY t.id_transaction, t.nom, t.montant
HAVING montant_reparti < t.montant
ORDER BY t.id_transaction DESC
LIMIT 10;


-- Test 6 : requête complexe, dépenses d'Alex par catégorie sur 3 mois
SET @id_utilisateur = 1;

SELECT cat.nom AS categorie,
       COUNT(DISTINCT r.id_transaction) AS nb_depenses,
       SUM(r.montant_affecte) AS total,
       ROUND(100 * SUM(r.montant_affecte) / (
           SELECT SUM(r2.montant_affecte)
           FROM v_mes_repartitions r2
           JOIN v_mes_transactions t2 ON t2.id_transaction = r2.id_transaction
           WHERE t2.date_transaction >= DATE_SUB(CURRENT_DATE, INTERVAL 3 MONTH)
       ), 1) AS part_pourcent
FROM v_mes_repartitions r
JOIN v_mes_transactions t ON t.id_transaction = r.id_transaction
JOIN CATEGORIE cat ON cat.id_categorie = r.id_categorie
WHERE t.date_transaction >= DATE_SUB(CURRENT_DATE, INTERVAL 3 MONTH)
GROUP BY cat.nom
HAVING SUM(r.montant_affecte) > 20
ORDER BY total DESC;


-- Test 7 : index idx_transactions_compte_date, sans et avec
ANALYZE TABLE TRANSACTIONS;

EXPLAIN ANALYZE
SELECT id_transaction, date_transaction, nom, montant
FROM TRANSACTIONS IGNORE INDEX (idx_transactions_compte_date)
WHERE id_compte = 9
  AND date_transaction BETWEEN '2026-10-01' AND '2026-10-31'
ORDER BY date_transaction;

EXPLAIN ANALYZE
SELECT id_transaction, date_transaction, nom, montant
FROM TRANSACTIONS
WHERE id_compte = 9
  AND date_transaction BETWEEN '2026-10-01' AND '2026-10-31'
ORDER BY date_transaction;


-- Test 8 : enregistrer une dépense répartie sur deux catégories
SET @id_utilisateur = 1;
SET @solde_avant = calculer_solde_compte(3);

CALL enregistrer_depense(3, 'Test dépense', 'Courses et bricolage', 10.00, CURRENT_DATE,
                         '[{"id_categorie": 1, "montant": 6.00}, {"id_categorie": 9, "montant": 4.00}]',
                         @id_test);

SELECT @id_test AS transaction_creee, @solde_avant AS solde_avant, calculer_solde_compte(3) AS solde_apres;

SELECT c.nom AS categorie, r.montant_affecte
FROM v_mes_repartitions r
JOIN CATEGORIE c ON c.id_categorie = r.id_categorie
WHERE r.id_transaction = @id_test;


-- Test 9 : opérations interdites, on attend 1 (refusé) partout
DROP PROCEDURE IF EXISTS tester_refus;

DELIMITER //

CREATE PROCEDURE tester_refus()
BEGIN
    DECLARE v_refus INT DEFAULT 0;
    DECLARE v_revenu INT;
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION SET v_refus = 1;

    SET @id_utilisateur = 5;

    SET v_refus = 0;
    CALL enregistrer_depense(8, 'Achat trop cher', NULL, 5000.00, CURRENT_DATE, '[]', @x);
    SET @refus_depense_trop_chere = v_refus;

    SELECT id_transaction INTO v_revenu
    FROM v_mes_transactions
    WHERE type = 'REVENU'
    ORDER BY montant DESC
    LIMIT 1;

    SET v_refus = 0;
    CALL supprimer_transaction(v_revenu);
    SET @refus_suppression_revenu = v_refus;

    SET @id_utilisateur = 1;

    SET v_refus = 0;
    CALL enregistrer_depense(3, 'Courses mal réparties', NULL, 10.00, CURRENT_DATE,
                             '[{"id_categorie": 1, "montant": 15.00}]', @x);
    SET @refus_repartition_trop_grande = v_refus;

    SET v_refus = 0;
    CALL enregistrer_depense(3, 'Doublon', NULL, 10.00, CURRENT_DATE,
                             '[{"id_categorie": 1, "montant": 3.00}, {"id_categorie": 1, "montant": 3.00}]', @x);
    SET @refus_categorie_en_double = v_refus;

    SET v_refus = 0;
    CALL enregistrer_depense(4, 'Intrusion', NULL, 1.00, CURRENT_DATE, '[]', @x);
    SET @refus_compte_de_camille = v_refus;

    SELECT id_transaction INTO v_revenu
    FROM v_mes_transactions
    WHERE type = 'REVENU'
    ORDER BY date_transaction DESC
    LIMIT 1;

    SET v_refus = 0;
    CALL affecter_categorie(v_revenu, 1, 5.00);
    SET @refus_revenu_reparti = v_refus;

    SET v_refus = 0;
    CALL modifier_transaction(@id_test, 'Test dépense', NULL, 5.00, NULL, NULL);
    SET @refus_montant_trop_petit = v_refus;

    SET v_refus = 0;
    UPDATE v_mes_comptes SET montant_initial = montant_initial + 1000 WHERE id_compte = 1;
    SET @refus_montant_initial = v_refus;

    SET v_refus = 0;
    INSERT INTO v_mes_comptes (nom, type, montant_initial, id_devise, id_utilisateur)
    VALUES ('Intrus', 'COURANT', 0, 1, 2);
    SET @refus_compte_pour_camille = v_refus;
END //

DELIMITER ;

CALL tester_refus();
DROP PROCEDURE tester_refus;

SELECT 'Dépense de 5000 € sur le compte de Hugo' AS operation, @refus_depense_trop_chere AS refuse
UNION ALL SELECT 'Suppression du plus gros revenu de Hugo', @refus_suppression_revenu
UNION ALL SELECT 'Répartition de 15 € sur une dépense de 10 €', @refus_repartition_trop_grande
UNION ALL SELECT 'Même catégorie deux fois dans une dépense', @refus_categorie_en_double
UNION ALL SELECT 'Alex ajoute une dépense sur le compte de Camille', @refus_compte_de_camille
UNION ALL SELECT 'Répartition d''un revenu', @refus_revenu_reparti
UNION ALL SELECT 'Montant d''une dépense inférieur à sa répartition', @refus_montant_trop_petit
UNION ALL SELECT 'Montant initial d''un compte qui a des opérations', @refus_montant_initial
UNION ALL SELECT 'Alex crée un compte au nom de Camille', @refus_compte_pour_camille;

SELECT COUNT(*) AS operations_refusees_enregistrees
FROM TRANSACTIONS
WHERE nom IN ('Achat trop cher', 'Courses mal réparties', 'Doublon', 'Intrusion');


-- Test 10 : vue matérialisée avant et après rafraîchissement
SET @id_utilisateur = 1;

SELECT 'avant' AS moment, rubrique, total, nb_operations, rafraichi_le
FROM v_mon_tableau_bord
WHERE mois = DATE_FORMAT(CURRENT_DATE, '%Y-%m-01')
  AND type = 'DEPENSE'
  AND rubrique IN ('Alimentation', 'Maison');

CALL rafraichir_tableau_bord();

SELECT 'après' AS moment, rubrique, total, nb_operations, rafraichi_le
FROM v_mon_tableau_bord
WHERE mois = DATE_FORMAT(CURRENT_DATE, '%Y-%m-01')
  AND type = 'DEPENSE'
  AND rubrique IN ('Alimentation', 'Maison');


-- Test 11 : comptes MySQL et droits
SELECT user, host, account_locked
FROM mysql.user
WHERE user LIKE 'flow%'
ORDER BY user;

SHOW GRANTS FOR 'flow_role_auth';
SHOW GRANTS FOR 'flow_role_utilisateur';
SHOW GRANTS FOR 'flow_role_admin';


-- Suppression de la dépense de test
SET @id_utilisateur = 1;
CALL supprimer_transaction(@id_test);
CALL rafraichir_tableau_bord();
SET @id_utilisateur = NULL;

SELECT COUNT(*) AS depenses_de_test_restantes
FROM TRANSACTIONS
WHERE nom = 'Test dépense';
