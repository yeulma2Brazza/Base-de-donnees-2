-- ====================
-- SCRIPT DES TRIGGERS 
-- ====================

-- Vérifier cohérence typePersonne lors de l'insertion dans CLIENT
DROP TRIGGER IF EXISTS trg_check_client_type$$
CREATE TRIGGER trg_check_client_type
BEFORE INSERT ON CLIENT
FOR EACH ROW
BEGIN
    DECLARE v_type VARCHAR(20);
    
    SELECT typePersonne INTO v_type
    FROM PERSONNE
    WHERE personneID = NEW.personneID;
    
    IF v_type IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'La personne n''existe pas';
    END IF;
    
    IF v_type != 'client' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'La personne doit avoir typePersonne = "client"';
    END IF;
END$$

-- Vérifier cohérence typePersonne lors de l'insertion dans VENDEUR
DROP TRIGGER IF EXISTS trg_check_vendeur_type$$
CREATE TRIGGER trg_check_vendeur_type
BEFORE INSERT ON VENDEUR
FOR EACH ROW
BEGIN
    DECLARE v_type VARCHAR(20);
    
    SELECT typePersonne INTO v_type
    FROM PERSONNE
    WHERE personneID = NEW.personneID;
    
    IF v_type IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'La personne n''existe pas';
    END IF;
    
    IF v_type != 'vendeur' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'La personne doit avoir typePersonne = "vendeur"';
    END IF;
END$$

--  Vérifier cohérence typePersonne lors de l'insertion dans ADMINISTRATEUR
DROP TRIGGER IF EXISTS trg_check_admin_type$$
CREATE TRIGGER trg_check_admin_type
BEFORE INSERT ON ADMINISTRATEUR
FOR EACH ROW
BEGIN
    DECLARE v_type VARCHAR(20);
    
    SELECT typePersonne INTO v_type
    FROM PERSONNE
    WHERE personneID = NEW.personneID;
    
    IF v_type IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'La personne n''existe pas';
    END IF;
    
    IF v_type != 'administrateur' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'La personne doit avoir typePersonne = "administrateur"';
    END IF;
END$$

-- Vérifier qu'un client n'a pas plus d'1 REER actif et 1 AV active
DROP TRIGGER IF EXISTS trg_check_limite_produits_client$$
CREATE TRIGGER trg_check_limite_produits_client
BEFORE INSERT ON PRODUIT
FOR EACH ROW
BEGIN
    DECLARE v_nb_reer INT DEFAULT 0;
    DECLARE v_nb_av INT DEFAULT 0;
    
    IF NEW.statut = 'actif' THEN
        
        IF NEW.typeSpecialise = 'REER' THEN
            SELECT COUNT(*) INTO v_nb_reer
            FROM PRODUIT
            WHERE personneID_client = NEW.personneID_client
              AND typeSpecialise = 'REER'
              AND statut = 'actif';
            
            IF v_nb_reer >= 1 THEN
                SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Le client possède déjà un REER actif. Maximum 1 REER actif par client.';
            END IF;
        END IF;
        
        IF NEW.typeSpecialise = 'AV' THEN
            SELECT COUNT(*) INTO v_nb_av
            FROM PRODUIT
            WHERE personneID_client = NEW.personneID_client
              AND typeSpecialise = 'AV'
              AND statut = 'actif';
            
            IF v_nb_av >= 1 THEN
                SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Le client possède déjà une AV active. Maximum 1 AV active par client.';
            END IF;
        END IF;
    END IF;
END$$

-- Vérifier limite lors de l'UPDATE du statut d'un produit
DROP TRIGGER IF EXISTS trg_check_limite_produits_client_update$$
CREATE TRIGGER trg_check_limite_produits_client_update
BEFORE UPDATE ON PRODUIT
FOR EACH ROW
BEGIN
    DECLARE v_nb_reer INT DEFAULT 0;
    DECLARE v_nb_av INT DEFAULT 0;
    
    IF OLD.statut != 'actif' AND NEW.statut = 'actif' THEN
        
        IF NEW.typeSpecialise = 'REER' THEN
            SELECT COUNT(*) INTO v_nb_reer
            FROM PRODUIT
            WHERE personneID_client = NEW.personneID_client
              AND typeSpecialise = 'REER'
              AND statut = 'actif'
              AND numSeq != NEW.numSeq; 
            
            IF v_nb_reer >= 1 THEN
                SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Le client possède déjà un REER actif';
            END IF;
        END IF;
        
        IF NEW.typeSpecialise = 'AV' THEN
            SELECT COUNT(*) INTO v_nb_av
            FROM PRODUIT
            WHERE personneID_client = NEW.personneID_client
              AND typeSpecialise = 'AV'
              AND statut = 'actif'
              AND numSeq != NEW.numSeq;
            
            IF v_nb_av >= 1 THEN
                SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Le client possède déjà une AV active';
            END IF;
        END IF;
    END IF;
END$$

--  Vérifier limite REER avant insertion
DROP TRIGGER IF EXISTS trg_check_limite_reer$$
CREATE TRIGGER trg_check_limite_reer
BEFORE INSERT ON REER
FOR EACH ROW
BEGIN
    DECLARE v_limite DECIMAL(12,2);
    DECLARE v_utilise DECIMAL(12,2);
    DECLARE v_disponible DECIMAL(12,2);
    DECLARE v_msg VARCHAR(255);
    
    SELECT limiteEpargneREER, montantUtiliseREER
    INTO v_limite, v_utilise
    FROM CLIENT
    WHERE personneID = NEW.personneID_client;
    
    SET v_disponible = v_limite - v_utilise;
    
    IF NEW.montantInitial > v_disponible THEN
        SET v_msg = CONCAT(
            'Montant dépasse la limite REER. Disponible: ',
            CAST(v_disponible AS CHAR),
            ' $. Demandé: ',
            CAST(NEW.montantInitial AS CHAR),
            ' $'
        );
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = v_msg;
    END IF;
END$$

--  Mettre à jour montantUtiliseREER après insertion REER
DROP TRIGGER IF EXISTS trg_update_montant_utilise_reer_insert$$
CREATE TRIGGER trg_update_montant_utilise_reer_insert
AFTER INSERT ON REER
FOR EACH ROW
BEGIN
    DECLARE v_statut VARCHAR(20);
    
    SELECT statut INTO v_statut
    FROM PRODUIT
    WHERE personneID_client = NEW.personneID_client
      AND numSeq = NEW.numSeq;
    
    IF v_statut = 'actif' THEN
        UPDATE CLIENT
        SET montantUtiliseREER = montantUtiliseREER + NEW.montantInitial
        WHERE personneID = NEW.personneID_client;
    END IF;
END$$

-- Mettre à jour montantUtiliseREER quand un REER est fermé
DROP TRIGGER IF EXISTS trg_update_montant_utilise_reer_fermeture$$
CREATE TRIGGER trg_update_montant_utilise_reer_fermeture
AFTER UPDATE ON PRODUIT
FOR EACH ROW
BEGIN
    DECLARE v_montant DECIMAL(12,2);
    
    IF OLD.statut = 'actif' AND NEW.statut = 'fermé' AND NEW.typeSpecialise = 'REER' THEN
        
        SELECT montantInitial INTO v_montant
        FROM REER
        WHERE personneID_client = NEW.personneID_client
          AND numSeq = NEW.numSeq;
        
        UPDATE CLIENT
        SET montantUtiliseREER = montantUtiliseREER - v_montant
        WHERE personneID = NEW.personneID_client;
    END IF;
END$$

--  Vérifier max 4 fonds actifs lors de l'insertion d'une assignation
DROP TRIGGER IF EXISTS trg_check_max_fonds_admin$$
CREATE TRIGGER trg_check_max_fonds_admin
BEFORE INSERT ON ASSIGNATION_FOND
FOR EACH ROW
BEGIN
    DECLARE v_nb_fonds INT DEFAULT 0;
    
    IF NEW.statut = 'actif' THEN
        
        SELECT COUNT(*) INTO v_nb_fonds
        FROM ASSIGNATION_FOND
        WHERE personneID_admin = NEW.personneID_admin
          AND statut = 'actif';
        
        IF v_nb_fonds >= 4 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'L''administrateur gère déjà 4 fonds actifs (maximum atteint)';
        END IF;
    END IF;
END$$

-- Vérifier max 4 fonds lors de la réactivation d'une assignation
DROP TRIGGER IF EXISTS trg_check_max_fonds_admin_update$$
CREATE TRIGGER trg_check_max_fonds_admin_update
BEFORE UPDATE ON ASSIGNATION_FOND
FOR EACH ROW
BEGIN
    DECLARE v_nb_fonds INT DEFAULT 0;
    
    IF OLD.statut != 'actif' AND NEW.statut = 'actif' THEN
        
        SELECT COUNT(*) INTO v_nb_fonds
        FROM ASSIGNATION_FOND
        WHERE personneID_admin = NEW.personneID_admin
          AND statut = 'actif'
          AND assignationID != OLD.assignationID;
        
        IF v_nb_fonds >= 4 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'L''administrateur gère déjà 4 fonds actifs';
        END IF;
    END IF;
END$$

--  Quand un administrateur est suspendu, redistribuer ses fonds
DROP TRIGGER IF EXISTS trg_suspendre_admin_redistribuer$$
CREATE TRIGGER trg_suspendre_admin_redistribuer
AFTER UPDATE ON ADMINISTRATEUR
FOR EACH ROW
BEGIN
    IF OLD.statut = 'actif' AND NEW.statut IN ('suspendu', 'inactif') THEN
        CALL redistribuer_fonds_orphelins(NEW.personneID);
    END IF;
END$$

--  Empêcher l'activation d'un admin sans autorisations valides
DROP TRIGGER IF EXISTS trg_check_autorisations_avant_activation$$
CREATE TRIGGER trg_check_autorisations_avant_activation
BEFORE UPDATE ON ADMINISTRATEUR
FOR EACH ROW
BEGIN
    IF OLD.statut != 'actif' AND NEW.statut = 'actif' THEN
        
        IF NOT verifier_autorisations_admin(NEW.personneID) THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'L''administrateur n''a pas toutes les autorisations requises (attestation AMF, inscription ordre, contrôle sécurité)';
        END IF;
    END IF;
END$$

-- TRIGGER POUR AUTOMATISER LA MISE À JOUR DU STATUT ADMIN
DROP TRIGGER IF EXISTS trg_check_autorisations_apres_update_attestation$$
CREATE TRIGGER trg_check_autorisations_apres_update_attestation
AFTER UPDATE ON ATTESTATION_AMF
FOR EACH ROW
BEGIN
    DECLARE v_type VARCHAR(20);
    
    SELECT typePersonne INTO v_type
    FROM PERSONNE
    WHERE personneID = NEW.personneID;
    
    IF v_type = 'administrateur' THEN
        IF NEW.description = 'échoue' THEN
            UPDATE ADMINISTRATEUR
            SET statut = 'suspendu'
            WHERE personneID = NEW.personneID
              AND statut = 'actif';
        END IF;
    END IF;
END$$

-- TRIGGERS POUR GARANTIR LA COHÉRENCE DES DONNÉES
DROP TRIGGER IF EXISTS trg_calculer_expiration_attestation$$
CREATE TRIGGER trg_calculer_expiration_attestation
BEFORE INSERT ON ATTESTATION_AMF
FOR EACH ROW
BEGIN
    IF NEW.dateExpiration IS NULL THEN
        SET NEW.dateExpiration = DATE_ADD(NEW.dateObtention, INTERVAL 3 YEAR);
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_calculer_expiration_controle$$
CREATE TRIGGER trg_calculer_expiration_controle
BEFORE INSERT ON CONTROLE_SECURITE
FOR EACH ROW
BEGIN
    IF NEW.dateExpiration IS NULL THEN
        SET NEW.dateExpiration = DATE_ADD(NEW.dateControle, INTERVAL 1 YEAR);
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_calculer_expiration_inscription$$
CREATE TRIGGER trg_calculer_expiration_inscription
BEFORE INSERT ON INSCRIPTION_ORDRE
FOR EACH ROW
BEGIN
    IF NEW.dateExpiration IS NULL THEN
        SET NEW.dateExpiration = DATE_ADD(NEW.dateInscription, INTERVAL 1 YEAR);
    END IF;
END$$