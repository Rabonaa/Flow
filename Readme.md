# Flow

Application de **gestion de finances personnelles** : chaque utilisateur suit ses comptes (courant, épargne, espèces), enregistre ses revenus et ses dépenses, répartit une dépense entre plusieurs catégories et consulte un tableau de bord mensuel ; un administrateur gère les utilisateurs, les catégories et les statistiques globales. L'application repose sur une architecture **MySQL 8.0** pilotée via une couche d'accès aux données (DAO).


---

## Architecture
```
Flow/
├── sql/
│   ├── 01_schema.sql                # Création des tables
│   ├── 02_data.sql                  # Insertion 
│   ├── 03_views.sql                 # Vues standards et vues matérialisées
│   ├── 04_functions_procedures.sql  # Fonctions métier et procédures transactionnelles
│   ├── 05_triggers.sql              # Déclencheurs (BEFORE/AFTER, ROW/STATEMENT)
│   ├── 06_security.sql              # Rôles applicatifs, privilèges et politiques Row-Level Security (RLS)
│   └── 07_tests.sql                 # Scénarios de démonstration, tests de sécurité et EXPLAIN ANALYZE
├── src/ 	                     # Code source de l'application (Modèles, DAO, Interfaces)
├── docs/                            # Rapport PDF, MCD / MLD
└── README.md
```
---
## Prérequis

* **Java :** JDK 17 ou supérieur
* **Gestionnaire de build :** Maven
* **SGBD :** MySQL 8.0 ou supérieur (compatible avec la gestion des rôles `SET ROLE` et vues)

---
## Ajout du fichier .env (même niveau que pom.xml)

Créer un fichier .env et y coller ces variables de connexions 

```code
DB_URL=jdbc:mysql://localhost:3306/flow?allowPublicKeyRetrieval=true
DB_AUTH_USER=flow_auth
DB_AUTH_PASSWORD="FlowAuth#2026"
DB_APP_USER=flow_app_user
DB_APP_PASSWORD="FlowUser#2026"
DB_ADMIN_USER=flow_app_admin
DB_ADMIN_PASSWORD="FlowAdmin#2026"
```
## Création et initialisation de la base de données (MySQL)

Les scripts SQL sont conçus pour être **entièrement rejouables de zéro** en les exécutant dans l'ordre numérique (de `01_schema.sql`à `07_tests`)

## Configuration de spring boot

```java
spring.datasource.url=jdbc:mysql://localhost:3306/flow_db?useSSL=false&serverTimezone=UTC&allowPublicKeyRetrieval=true
spring.datasource.username=flow_app_user
spring.datasource.password=votre_mot_de_passe_applicatif
spring.datasource.driver-class-name=com.mysql.cj.jdbc.Driver
spring.jpa.hibernate.ddl-auto=none
```
## Compiler et démarrer le serveur Spring Boot (avec maven installé)
```bash
mvn clean spring-boot:run
```

## Accéder à l'application
Une fois le serveur démarré, l'application est accessible depuis votre navigateur à l'adresse : <http://localhost:8080>
