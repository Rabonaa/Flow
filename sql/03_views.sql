SET NAMES utf8mb4;
USE flow;

CREATE USER IF NOT EXISTS 'flow_owner'@'localhost' IDENTIFIED BY 'FlowOwner#Verrouille2026' ACCOUNT LOCK;
ALTER USER 'flow_owner'@'localhost' ACCOUNT LOCK;
GRANT ALL PRIVILEGES ON flow.* TO 'flow_owner'@'localhost';

DROP FUNCTION IF EXISTS uid_session;

CREATE DEFINER = 'flow_owner'@'localhost' FUNCTION uid_session()
    RETURNS INT
    NOT DETERMINISTIC
    NO SQL
    SQL SECURITY DEFINER
    RETURN @id_utilisateur;

CREATE OR REPLACE
    DEFINER = 'flow_owner'@'localhost'
    SQL SECURITY DEFINER
VIEW v_mes_comptes AS
SELECT id_compte, nom, type, montant_initial, id_devise, id_utilisateur
FROM COMPTE
WHERE id_utilisateur = uid_session()
    WITH CASCADED CHECK OPTION;

CREATE OR REPLACE
    DEFINER = 'flow_owner'@'localhost'
    SQL SECURITY DEFINER
VIEW v_mes_transactions AS
SELECT t.id_transaction, t.nom, t.description, t.type, t.montant,
       t.date_transaction, t.id_compte, t.id_source
FROM TRANSACTIONS t
         JOIN COMPTE c ON c.id_compte = t.id_compte
WHERE c.id_utilisateur = uid_session();

CREATE OR REPLACE
    DEFINER = 'flow_owner'@'localhost'
    SQL SECURITY DEFINER
VIEW v_mes_repartitions AS
SELECT v.id_categorie, v.id_transaction, v.montant_affecte
FROM Classer_depense v
         JOIN TRANSACTIONS t ON t.id_transaction = v.id_transaction
         JOIN COMPTE c ON c.id_compte = t.id_compte
WHERE c.id_utilisateur = uid_session();

-- Calcul du tableau de bord : total par utilisateur, mois, devise et type.
CREATE OR REPLACE
    DEFINER = 'flow_owner'@'localhost'
    SQL SECURITY DEFINER
VIEW v_calcul_tableau_bord AS
SELECT c.id_utilisateur,
       DATE_FORMAT(t.date_transaction, '%Y-%m-01') AS mois,
       d.code AS devise,
       t.type,
       SUM(t.montant) AS total,
       COUNT(*) AS nb_operations
FROM TRANSACTIONS t
         JOIN COMPTE c ON c.id_compte = t.id_compte
         JOIN DEVISE d ON d.id_devise = c.id_devise
GROUP BY c.id_utilisateur, mois, d.code, t.type;

-- Vue matérialisée émulée : table stockée, rafraîchie par rafraichir_tableau_bord().
DROP TABLE IF EXISTS mv_tableau_bord;

CREATE TABLE mv_tableau_bord (
    id_utilisateur  INT            NOT NULL,
    mois            DATE           NOT NULL,
    devise          VARCHAR(3)     NOT NULL,
    type            VARCHAR(10)    NOT NULL,
    total           DECIMAL(15,2)  NOT NULL,
    nb_operations   INT            NOT NULL,
    rafraichi_le    DATETIME       NOT NULL,
    CONSTRAINT pk_mv_tableau_bord PRIMARY KEY (id_utilisateur, mois, devise, type)
) ENGINE = InnoDB;

INSERT INTO mv_tableau_bord (id_utilisateur, mois, devise, type, total, nb_operations, rafraichi_le)
SELECT id_utilisateur, mois, devise, type, total, nb_operations, NOW()
FROM v_calcul_tableau_bord;

CREATE OR REPLACE
    DEFINER = 'flow_owner'@'localhost'
    SQL SECURITY DEFINER
VIEW v_mon_tableau_bord AS
SELECT mois, devise, type, total, nb_operations, rafraichi_le
FROM mv_tableau_bord
WHERE id_utilisateur = uid_session();

CREATE OR REPLACE
    DEFINER = 'flow_owner'@'localhost'
    SQL SECURITY DEFINER
VIEW v_admin_statistiques AS
SELECT DATE_FORMAT(t.date_transaction, '%Y-%m-01') AS mois,
       COUNT(DISTINCT c.id_utilisateur) AS utilisateurs_actifs,
       COUNT(*) AS nb_transactions,
       SUM(CASE WHEN t.type = 'REVENU' THEN 1 ELSE 0 END) AS nb_revenus,
       SUM(CASE WHEN t.type = 'DEPENSE' THEN 1 ELSE 0 END) AS nb_depenses
FROM TRANSACTIONS t
         JOIN COMPTE c ON c.id_compte = t.id_compte
GROUP BY mois;
