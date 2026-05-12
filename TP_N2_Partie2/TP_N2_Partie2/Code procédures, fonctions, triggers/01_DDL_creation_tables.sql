-- ============================================================================
-- Script de création de la base de données GoFinance
-- ============================================================================

-- Créer la base de données
CREATE DATABASE IF NOT EXISTS gofinance
CHARACTER SET utf8mb4
COLLATE utf8mb4_unicode_ci;

USE gofinance;

-- Table QUALIFICATION
CREATE TABLE QUALIFICATION (
    qualifID INT AUTO_INCREMENT PRIMARY KEY,
    nom VARCHAR(100) NOT NULL,
    ordreAssocieProfessionnel VARCHAR(100) NOT NULL,
    
    CONSTRAINT check_nom_qualification
        CHECK (nom IN ('administration', 'comptabilité')),
    
    UNIQUE KEY uk_nom (nom)
) ENGINE=InnoDB COMMENT='Qualifications professionnelles des administrateurs';

-- Table ZONE_GEOGRAPHIQUE
CREATE TABLE ZONE_GEOGRAPHIQUE (
    zoneID INT AUTO_INCREMENT PRIMARY KEY,
    nom VARCHAR(100) NOT NULL,
    code VARCHAR(5) NOT NULL,
    
    UNIQUE KEY uk_code (code)
) ENGINE=InnoDB COMMENT='Zones géographiques pour produits internationaux';

-- Table PERSONNE (superclasse)
CREATE TABLE PERSONNE (
    personneID INT AUTO_INCREMENT PRIMARY KEY,
    NAS VARCHAR(11) NOT NULL,
    nom VARCHAR(255) NOT NULL,
    prenom VARCHAR(255) NOT NULL,
    adresse VARCHAR(255),
    numTel VARCHAR(15),
    typePersonne VARCHAR(20) NOT NULL,
    
    CONSTRAINT check_type_personne
        CHECK (typePersonne IN ('client', 'vendeur', 'administrateur')),
    
    UNIQUE KEY uk_nas (NAS),
    INDEX idx_type (typePersonne),
    INDEX idx_nom_prenom (nom, prenom)
) ENGINE=InnoDB COMMENT='Superclasse regroupant tous les acteurs du système';

-- Table CLIENT (hérite de PERSONNE)
CREATE TABLE CLIENT (
    personneID INT PRIMARY KEY,
    nomEmployeur VARCHAR(255),
    limiteEpargneREER DECIMAL(12,2) NOT NULL DEFAULT 0,
    montantUtiliseREER DECIMAL(12,2) NOT NULL DEFAULT 0,
    
    CONSTRAINT fk_client_personne
        FOREIGN KEY (personneID)
        REFERENCES PERSONNE(personneID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT check_montants_reer
        CHECK (montantUtiliseREER >= 0 
               AND montantUtiliseREER <= limiteEpargneREER)
) ENGINE=InnoDB COMMENT='Clients achetant des produits financiers';

-- Table VENDEUR (hérite de PERSONNE)
CREATE TABLE VENDEUR (
    personneID INT PRIMARY KEY,
    statut VARCHAR(20) NOT NULL DEFAULT 'actif',
    
    CONSTRAINT fk_vendeur_personne
        FOREIGN KEY (personneID)
        REFERENCES PERSONNE(personneID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT check_statut_vendeur
        CHECK (statut IN ('actif', 'suspendu', 'inactif')),
    
    INDEX idx_statut (statut)
) ENGINE=InnoDB COMMENT='Vendeurs à commission';

-- Table ADMINISTRATEUR employés de GoFinance (hérite de PERSONNE)
CREATE TABLE ADMINISTRATEUR (
    personneID INT PRIMARY KEY,
    matricule VARCHAR(20) NOT NULL,
    role VARCHAR(50) NOT NULL DEFAULT 'administrateur de portefolio',
    statut VARCHAR(20) NOT NULL DEFAULT 'actif',
    qualifID INT NOT NULL,
    
    CONSTRAINT fk_admin_personne
        FOREIGN KEY (personneID)
        REFERENCES PERSONNE(personneID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT fk_admin_qualification
        FOREIGN KEY (qualifID)
        REFERENCES QUALIFICATION(qualifID)
        ON UPDATE CASCADE,
    
    CONSTRAINT check_statut_admin
        CHECK (statut IN ('actif', 'suspendu', 'inactif')),
    
    UNIQUE KEY uk_matricule (matricule),
    INDEX idx_statut (statut),
    INDEX idx_qualif (qualifID)
) ENGINE=InnoDB COMMENT='Administrateurs de portefolio (employés)';

-- Table ATTESTATION_AMF
CREATE TABLE ATTESTATION_AMF (
    attestationID INT AUTO_INCREMENT PRIMARY KEY,
    personneID INT NOT NULL,
    numIdentifAMF VARCHAR(50) NOT NULL,
    dateObtention DATE NOT NULL,
    dateExpiration DATE NOT NULL,
    
    -- Colonne virtuelle calculée automatiquement
    description VARCHAR(50) GENERATED ALWAYS AS (
        CASE 
            WHEN dateExpiration < CURDATE() THEN 'échoue'
            WHEN DATEDIFF(dateExpiration, CURDATE()) <= 90 THEN 'à renouveler'
            ELSE 'valide'
        END
    ) VIRTUAL,
    
    -- Colonne calculée pour faciliter les requêtes
    joursRestants INT GENERATED ALWAYS AS (
        DATEDIFF(dateExpiration, CURDATE())
    ) VIRTUAL,
    
    CONSTRAINT fk_attestation_personne
        FOREIGN KEY (personneID)
        REFERENCES PERSONNE(personneID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    INDEX idx_personne (personneID),
    INDEX idx_expiration (dateExpiration),
    INDEX idx_num_identif (numIdentifAMF)
) ENGINE=InnoDB COMMENT='Attestations AMF (renouvelables tous les 3 ans)';

-- Table CONTROLE_SECURITE
CREATE TABLE CONTROLE_SECURITE (
    controleID INT AUTO_INCREMENT PRIMARY KEY,
    personneID INT NOT NULL,
    dateControle DATE NOT NULL,
    coteCredit VARCHAR(50),
    resultatCasier VARCHAR(255),
    statutControle VARCHAR(20) NOT NULL,
    dateExpiration DATE NOT NULL,
    
    CONSTRAINT fk_controle_personne
        FOREIGN KEY (personneID)
        REFERENCES PERSONNE(personneID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT check_statut_controle
        CHECK (statutControle IN ('réussi', 'échoué', 'en_attente')),
    
    INDEX idx_personne (personneID),
    INDEX idx_expiration (dateExpiration),
    INDEX idx_statut (statutControle)
) ENGINE=InnoDB COMMENT='Contrôles de sécurité annuels obligatoires';

-- Table INSCRIPTION_ORDRE
CREATE TABLE INSCRIPTION_ORDRE (
    inscriptionID INT AUTO_INCREMENT PRIMARY KEY,
    personneID_admin INT NOT NULL,
    numOrdre VARCHAR(50) NOT NULL,
    qualificationID INT NOT NULL,
    dateInscription DATE NOT NULL,
    dateExpiration DATE NOT NULL,
    statut VARCHAR(20) NOT NULL,
    
    CONSTRAINT fk_inscription_admin
        FOREIGN KEY (personneID_admin)
        REFERENCES ADMINISTRATEUR(personneID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT fk_inscription_qualification
        FOREIGN KEY (qualificationID)
        REFERENCES QUALIFICATION(qualifID)
        ON UPDATE CASCADE,
    
    CONSTRAINT check_statut_inscription
        CHECK (statut IN ('actif', 'expiré', 'suspendu')),
    
    INDEX idx_admin (personneID_admin),
    INDEX idx_expiration (dateExpiration),
    INDEX idx_statut (statut)
) ENGINE=InnoDB COMMENT='Inscriptions aux ordres professionnels';

-- Table PRODUIT_INVESTISSEMENT
CREATE TABLE PRODUIT_INVESTISSEMENT (
    prodInvestID INT AUTO_INCREMENT PRIMARY KEY,
    nom VARCHAR(255) NOT NULL,
    description TEXT,
    typeComposition VARCHAR(50) NOT NULL,
    pctActionsCAN DECIMAL(5,2) NOT NULL DEFAULT 0,
    pctActionsINT DECIMAL(5,2) NOT NULL DEFAULT 0,
    pctObligationsCAN DECIMAL(5,2) NOT NULL DEFAULT 0,
    pctObligationsINT DECIMAL(5,2) NOT NULL DEFAULT 0,
    zoneGeographiqueID INT,
    dateCreation DATE NOT NULL,
    statut VARCHAR(20) NOT NULL DEFAULT 'actif',
    
    CONSTRAINT fk_prodinvest_zone
        FOREIGN KEY (zoneGeographiqueID)
        REFERENCES ZONE_GEOGRAPHIQUE(zoneID)
        ON UPDATE CASCADE
        ON DELETE SET NULL,
    
    CONSTRAINT check_type_composition
        CHECK (typeComposition IN ('actions', 'obligations', 'mixte')),
    
    CONSTRAINT check_statut_prodinvest
        CHECK (statut IN ('actif', 'archivé')),
        
    CONSTRAINT check_pourcentages_100
        CHECK (pctActionsCAN + pctActionsINT + pctObligationsCAN + pctObligationsINT = 100.00),
    
    INDEX idx_statut (statut),
    INDEX idx_type (typeComposition)
) ENGINE=InnoDB COMMENT='Plans de placement (fonds) vendus aux clients';

-- Table ASSIGNATION_FOND
CREATE TABLE ASSIGNATION_FOND (
    assignationID INT AUTO_INCREMENT PRIMARY KEY,
    personneID_admin INT NOT NULL,
    produitInvestissementID INT NOT NULL,
    dateDebut DATE NOT NULL,
    dateFin DATE,
    statut VARCHAR(20) NOT NULL DEFAULT 'actif',
    
    CONSTRAINT fk_assignation_admin
        FOREIGN KEY (personneID_admin)
        REFERENCES ADMINISTRATEUR(personneID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT fk_assignation_prodinvest
        FOREIGN KEY (produitInvestissementID)
        REFERENCES PRODUIT_INVESTISSEMENT(prodInvestID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT check_statut_assignation
        CHECK (statut IN ('actif', 'terminé')),
    
    INDEX idx_admin (personneID_admin),
    INDEX idx_fond (produitInvestissementID),
    INDEX idx_statut (statut),
    INDEX idx_dates (dateDebut, dateFin)
) ENGINE=InnoDB COMMENT='Assignation des fonds aux administrateurs (max 4 actifs par admin)';

-- Table PRODUIT
CREATE TABLE PRODUIT (
    personneID_client INT NOT NULL,
    numSeq INT NOT NULL AUTO_INCREMENT,
    dateAchat DATE NOT NULL,
    personneID_vendeur INT NOT NULL,
    produitInvestissementID INT NOT NULL,
    statut VARCHAR(20) NOT NULL DEFAULT 'actif',
    montantActuel DECIMAL(12,2),
    typeSpecialise VARCHAR(10) NOT NULL,
    
    PRIMARY KEY (personneID_client, numSeq),
    
    CONSTRAINT fk_produit_client
        FOREIGN KEY (personneID_client)
        REFERENCES CLIENT(personneID)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT fk_produit_vendeur
        FOREIGN KEY (personneID_vendeur)
        REFERENCES VENDEUR(personneID)
        ON UPDATE CASCADE,
    
    CONSTRAINT fk_produit_investissement
        FOREIGN KEY (produitInvestissementID)
        REFERENCES PRODUIT_INVESTISSEMENT(prodInvestID)
        ON UPDATE CASCADE,
    
    CONSTRAINT check_statut_produit
        CHECK (statut IN ('actif', 'fermé', 'suspendu')),
    
    CONSTRAINT check_type_specialise
        CHECK (typeSpecialise IN ('REER', 'AV')),
    
    INDEX idx_client (personneID_client),
    INDEX idx_vendeur (personneID_vendeur),
    INDEX idx_investissement (produitInvestissementID),
    INDEX idx_statut (statut),
    INDEX idx_type (typeSpecialise)
) ENGINE=InnoDB COMMENT='Produits financiers détenus par les clients';

-- Table REER
CREATE TABLE REER (
    personneID_client INT NOT NULL,
    numSeq INT NOT NULL,
    tauxInteret DECIMAL(5,2) NOT NULL,
    montantInitial DECIMAL(12,2) NOT NULL,
    terme INT NOT NULL,
    
    PRIMARY KEY (personneID_client, numSeq),
    
    CONSTRAINT fk_reer_produit
        FOREIGN KEY (personneID_client, numSeq)
        REFERENCES PRODUIT(personneID_client, numSeq)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT check_taux_positif
        CHECK (tauxInteret >= 0),
    
    CONSTRAINT check_montant_positif
        CHECK (montantInitial > 0),
    
    CONSTRAINT check_terme_positif
        CHECK (terme > 0)
) ENGINE=InnoDB COMMENT='REER - Régimes enregistrés épargne-retraite';

-- Table AV
CREATE TABLE AV (
    personneID_client INT NOT NULL,
    numSeq INT NOT NULL,
    fraisMensuels DECIMAL(10,2) NOT NULL,
    montantAssure DECIMAL(12,2) NOT NULL,
    
    PRIMARY KEY (personneID_client, numSeq),
    
    CONSTRAINT fk_av_produit
        FOREIGN KEY (personneID_client, numSeq)
        REFERENCES PRODUIT(personneID_client, numSeq)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    
    CONSTRAINT check_frais_positif
        CHECK (fraisMensuels >= 0),
    
    CONSTRAINT check_montant_assure_positif
        CHECK (montantAssure > 0)
) ENGINE=InnoDB COMMENT='AV - Assurances-vie';

-- Qualifications
INSERT INTO QUALIFICATION (nom, ordreAssocieProfessionnel) VALUES
('comptabilité', 'Ordre des CPA du Québec'),
('administration', 'Ordre des administrateurs agréés du Québec');

-- Zones géographiques
INSERT INTO ZONE_GEOGRAPHIQUE (nom, code) VALUES
('États-Unis d''Amérique', 'USA'),
('Union européenne', 'EU'),
('Royaume-Uni', 'UK'),
('Chine', 'CN'),
('Japon', 'JP'),
('Suisse', 'CH'),
('Australie', 'AU'),
('Norvège', 'NO'),
('Islande', 'IS'),
('Brésil', 'BR'),
('Mexique', 'MX'),
('Chili', 'CL');

-- VUES UTILES
--  Produits avec NAS du client 
CREATE OR REPLACE VIEW V_PRODUIT_AVEC_NAS AS
SELECT 
    p.*,
    per.NAS as clientNAS,
    per_v.NAS as vendeurNAS
FROM PRODUIT p
JOIN CLIENT c ON p.personneID_client = c.personneID
JOIN PERSONNE per ON c.personneID = per.personneID
JOIN VENDEUR v ON p.personneID_vendeur = v.personneID
JOIN PERSONNE per_v ON v.personneID = per_v.personneID;

-- Attestations avec informations de la personne
CREATE OR REPLACE VIEW V_ATTESTATION_COMPLETE AS
SELECT 
    att.*,
    p.NAS,
    p.nom,
    p.prenom,
    p.typePersonne,
    CASE 
        WHEN p.typePersonne = 'administrateur' THEN a.matricule
        ELSE NULL
    END as matricule
FROM ATTESTATION_AMF att
JOIN PERSONNE p ON att.personneID = p.personneID
LEFT JOIN ADMINISTRATEUR a ON p.personneID = a.personneID;

-- Contrôles avec informations de la personne
CREATE OR REPLACE VIEW V_CONTROLE_COMPLET AS
SELECT 
    cs.*,
    p.NAS,
    p.nom,
    p.prenom,
    p.typePersonne,
    DATEDIFF(cs.dateExpiration, CURDATE()) as joursRestants,
    CASE 
        WHEN p.typePersonne = 'administrateur' THEN a.matricule
        ELSE NULL
    END as matricule
FROM CONTROLE_SECURITE cs
JOIN PERSONNE p ON cs.personneID = p.personneID
LEFT JOIN ADMINISTRATEUR a ON p.personneID = a.personneID;

--  Administrateurs avec nombre de fonds gérés
CREATE OR REPLACE VIEW V_ADMIN_AVEC_FONDS AS
SELECT 
    a.*,
    p.NAS,
    p.nom,
    p.prenom,
    p.adresse,
    p.numTel,
    q.nom as qualification,
    COALESCE(
        (SELECT COUNT(*)
         FROM ASSIGNATION_FOND af
         WHERE af.personneID_admin = a.personneID
           AND af.statut = 'actif'),
        0
    ) as nb_fonds_actifs
FROM ADMINISTRATEUR a
JOIN PERSONNE p ON a.personneID = p.personneID
JOIN QUALIFICATION q ON a.qualifID = q.qualifID;

-- FIN DU SCRIPT DE CRÉATION

SELECT 'Base de données GoFinance créée avec succès!' as Message;
SELECT COUNT(*) as NombreTables FROM information_schema.tables 
WHERE table_schema = 'gofinance' AND table_type = 'BASE TABLE';