-- ============================================
-- Script des PROCÉDURES STOCKÉES et FONCTIONS
-- ============================================

-- Vérifier si un administrateur a toutes les autorisations requises
DROP FUNCTION IF EXISTS verifier_autorisations_admin$$
CREATE FUNCTION verifier_autorisations_admin(
    p_personneID INT
)
RETURNS BOOLEAN
DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_attestation_valide INT DEFAULT 0;
    DECLARE v_inscription_valide INT DEFAULT 0;
    DECLARE v_controle_valide INT DEFAULT 0;
    
    -- Vérifier attestation AMF valide
    SELECT COUNT(*) INTO v_attestation_valide
    FROM ATTESTATION_AMF att
    WHERE att.personneID = p_personneID
      AND att.description = 'valide'
      AND att.dateExpiration > CURDATE();
    
    -- Vérifier inscription ordre active
    SELECT COUNT(*) INTO v_inscription_valide
    FROM INSCRIPTION_ORDRE io
    WHERE io.personneID_admin = p_personneID
      AND io.statut = 'actif'
      AND io.dateExpiration > CURDATE();
    
    -- Vérifier contrôle sécurité valide (moins d'un an ET réussi)
    SELECT COUNT(*) INTO v_controle_valide
    FROM CONTROLE_SECURITE cs
    WHERE cs.personneID = p_personneID
      AND cs.dateExpiration > CURDATE()
      AND cs.statutControle = 'réussi';
    
    -- Retourner TRUE si toutes les conditions sont remplies
    IF v_attestation_valide > 0 
       AND v_inscription_valide > 0 
       AND v_controle_valide > 0 THEN
        RETURN TRUE;
    ELSE
        RETURN FALSE;
    END IF;
END$$

--  Créer un CLIENT complet
DROP PROCEDURE IF EXISTS creer_client$$
CREATE PROCEDURE creer_client(
    IN p_nas VARCHAR(11),
    IN p_nom VARCHAR(255),
    IN p_prenom VARCHAR(255),
    IN p_adresse VARCHAR(255),
    IN p_numTel VARCHAR(15),
    IN p_nomEmployeur VARCHAR(255),
    IN p_limiteREER DECIMAL(12,2),
    OUT p_personneID INT
)
BEGIN
    INSERT INTO PERSONNE (NAS, nom, prenom, adresse, numTel, typePersonne)
    VALUES (p_nas, p_nom, p_prenom, p_adresse, p_numTel, 'client');
    
    SET p_personneID = LAST_INSERT_ID();
    
    INSERT INTO CLIENT (personneID, nomEmployeur, limiteEpargneREER, montantUtiliseREER)
    VALUES (p_personneID, p_nomEmployeur, p_limiteREER, 0);
    
    SELECT p_personneID AS nouveauClientID, 
           p_nas AS NAS,
           CONCAT(p_prenom, ' ', p_nom) AS nomComplet;
END$$

--  Créer un VENDEUR complet
DROP PROCEDURE IF EXISTS creer_vendeur$$
CREATE PROCEDURE creer_vendeur(
    IN p_nas VARCHAR(11),
    IN p_nom VARCHAR(255),
    IN p_prenom VARCHAR(255),
    IN p_adresse VARCHAR(255),
    IN p_numTel VARCHAR(15),
    OUT p_personneID INT
)
BEGIN
    INSERT INTO PERSONNE (NAS, nom, prenom, adresse, numTel, typePersonne)
    VALUES (p_nas, p_nom, p_prenom, p_adresse, p_numTel, 'vendeur');
    
    SET p_personneID = LAST_INSERT_ID();
    
    INSERT INTO VENDEUR (personneID, statut)
    VALUES (p_personneID, 'actif');
    
    SELECT p_personneID AS nouveauVendeurID,
           p_nas AS NAS,
           CONCAT(p_prenom, ' ', p_nom) AS nomComplet;
END$$

-- Créer un ADMINISTRATEUR 
DROP PROCEDURE IF EXISTS creer_administrateur$$
CREATE PROCEDURE creer_administrateur(
    IN p_nas VARCHAR(11),
    IN p_nom VARCHAR(255),
    IN p_prenom VARCHAR(255),
    IN p_adresse VARCHAR(255),
    IN p_numTel VARCHAR(15),
    IN p_matricule VARCHAR(20),
    IN p_qualifID INT,
    OUT p_personneID INT
)
BEGIN
    INSERT INTO PERSONNE (NAS, nom, prenom, adresse, numTel, typePersonne)
    VALUES (p_nas, p_nom, p_prenom, p_adresse, p_numTel, 'administrateur');
    
    SET p_personneID = LAST_INSERT_ID();
    
    INSERT INTO ADMINISTRATEUR (personneID, matricule, role, statut, qualifID)
    VALUES (p_personneID, p_matricule, 'administrateur de portefolio', 'actif', p_qualifID);
    
    SELECT p_personneID AS nouveauAdminID,
           p_nas AS NAS,
           p_matricule AS matricule,
           CONCAT(p_prenom, ' ', p_nom) AS nomComplet;
END$$

--Créer un produit d'investissement avec assignation automatique
DROP PROCEDURE IF EXISTS creer_produit_investissement$$
CREATE PROCEDURE creer_produit_investissement(
    IN p_nom VARCHAR(255),
    IN p_description TEXT,
    IN p_typeComposition VARCHAR(50),
    IN p_pctActionsCAN DECIMAL(5,2),
    IN p_pctActionsINT DECIMAL(5,2),
    IN p_pctObligationsCAN DECIMAL(5,2),
    IN p_pctObligationsINT DECIMAL(5,2),
    IN p_zoneGeographiqueID INT,
    OUT p_prodInvestID INT
)
BEGIN
    DECLARE v_adminID INT;
    
    -- Vérifier que les pourcentages totalisent 100%
    IF (p_pctActionsCAN + p_pctActionsINT + p_pctObligationsCAN + p_pctObligationsINT) != 100.00 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Les pourcentages doivent totaliser 100%';
    END IF;
    
    -- Créer le produit d'investissement
    INSERT INTO PRODUIT_INVESTISSEMENT (
        nom, description, typeComposition,
        pctActionsCAN, pctActionsINT, pctObligationsCAN, pctObligationsINT,
        zoneGeographiqueID, dateCreation, statut
    ) VALUES (
        p_nom, p_description, p_typeComposition,
        p_pctActionsCAN, p_pctActionsINT, p_pctObligationsCAN, p_pctObligationsINT,
        p_zoneGeographiqueID, CURDATE(), 'actif'
    );
    
    SET p_prodInvestID = LAST_INSERT_ID();
    
    -- Trouver un administrateur disponible
    CALL get_admin_disponible(v_adminID);
    
    IF v_adminID IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Aucun administrateur disponible pour gérer ce fond';
    END IF;
    
    INSERT INTO ASSIGNATION_FOND (
        personneID_admin, produitInvestissementID, dateDebut, dateFin, statut
    ) VALUES (
        v_adminID, p_prodInvestID, CURDATE(), NULL, 'actif'
    );
    
    SELECT p_prodInvestID AS nouveauProduitID,
           v_adminID AS administrateurAssigne,
           p_nom AS nomProduit;
END$$

-- Trouver un administrateur disponible (avec moins de 4 fonds actifs)
DROP PROCEDURE IF EXISTS get_admin_disponible$$
CREATE PROCEDURE get_admin_disponible(
    OUT p_personneID INT
)
BEGIN
    SELECT a.personneID INTO p_personneID
    FROM ADMINISTRATEUR a
    WHERE a.statut = 'actif'
      AND (
          SELECT COUNT(*)
          FROM ASSIGNATION_FOND af
          WHERE af.personneID_admin = a.personneID
            AND af.statut = 'actif'
      ) < 4
      
      AND verifier_autorisations_admin(a.personneID) = TRUE
    ORDER BY (
       
        SELECT COUNT(*)
        FROM ASSIGNATION_FOND af
        WHERE af.personneID_admin = a.personneID
          AND af.statut = 'actif'
    ) ASC
    LIMIT 1;
END$$

-- Redistribuer les fonds orphelins d'un administrateur
DROP PROCEDURE IF EXISTS redistribuer_fonds_orphelins$$
CREATE PROCEDURE redistribuer_fonds_orphelins(
    IN p_adminPersonneID INT
)
redistribuer_fonds_orphelins: BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_fondID INT;
    DECLARE v_nouvelAdminID INT;
    DECLARE v_nbFondsOrphelins INT;
    DECLARE v_matricule VARCHAR(20);
    
    -- Curseur pour parcourir les fonds orphelins
    DECLARE cur_fonds CURSOR FOR
        SELECT produitInvestissementID
        FROM ASSIGNATION_FOND
        WHERE personneID_admin = p_adminPersonneID
          AND statut = 'actif';
    
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;
    
    -- Récupérer la matricule pour le message
    SELECT matricule INTO v_matricule
    FROM ADMINISTRATEUR
    WHERE personneID = p_adminPersonneID;
    
    -- Compter le nombre de fonds à redistribuer
    SELECT COUNT(*) INTO v_nbFondsOrphelins
    FROM ASSIGNATION_FOND
    WHERE personneID_admin = p_adminPersonneID
      AND statut = 'actif';
    
    -- Si aucun fond à redistribuer
    IF v_nbFondsOrphelins = 0 THEN
        SELECT CONCAT('L''administrateur ', v_matricule, ' n''a aucun fond actif à redistribuer') AS message;
        LEAVE redistribuer_fonds_orphelins;
    END IF;
    
    SELECT CONCAT('Début de la redistribution de ', v_nbFondsOrphelins, ' fond(s) de l''administrateur ', v_matricule) AS message;
    
    -- Ouvrir le curseur
    OPEN cur_fonds;
    
    read_loop: LOOP
        FETCH cur_fonds INTO v_fondID;
        IF done THEN
            LEAVE read_loop;
        END IF;
        
        -- Trouver un administrateur disponible
        CALL get_admin_disponible(v_nouvelAdminID);
        
        IF v_nouvelAdminID IS NULL THEN
            CLOSE cur_fonds;
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Aucun administrateur disponible pour gérer les fonds orphelins. Bris de service critique!';
        END IF;
        
        -- Terminer l'ancienne assignation
        UPDATE ASSIGNATION_FOND
        SET dateFin = CURDATE(),
            statut = 'terminé'
        WHERE produitInvestissementID = v_fondID
          AND personneID_admin = p_adminPersonneID
          AND statut = 'actif';
        
        -- Créer la nouvelle assignation
        INSERT INTO ASSIGNATION_FOND (
            personneID_admin,
            produitInvestissementID,
            dateDebut,
            dateFin,
            statut
        ) VALUES (
            v_nouvelAdminID,
            v_fondID,
            CURDATE(),
            NULL,
            'actif'
        );
        
    END LOOP;
    
    CLOSE cur_fonds;
    
    SELECT CONCAT('Redistribution réussie: ', v_nbFondsOrphelins, ' fond(s) réassigné(s)') AS resultat;
END$$

--Suspendre un administrateur et redistribuer ses fonds
DROP PROCEDURE IF EXISTS suspendre_administrateur$$
CREATE PROCEDURE suspendre_administrateur(
    IN p_adminPersonneID INT,
    IN p_motif VARCHAR(255)
)
suspendre_administrateur: BEGIN
    DECLARE v_matricule VARCHAR(20);
    DECLARE v_statut_actuel VARCHAR(20);
    
    SELECT matricule, statut INTO v_matricule, v_statut_actuel
    FROM ADMINISTRATEUR
    WHERE personneID = p_adminPersonneID;
    
    IF v_matricule IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Administrateur non trouvé';
    END IF;
    
    IF v_statut_actuel != 'actif' THEN
        SELECT CONCAT('L''administrateur ', v_matricule, ' est déjà ', v_statut_actuel) AS message;
        LEAVE suspendre_administrateur;
    END IF;
    
    SELECT CONCAT('Suspension de l''administrateur ', v_matricule, '. Motif: ', p_motif) AS message;
    
    UPDATE ADMINISTRATEUR
    SET statut = 'suspendu'
    WHERE personneID = p_adminPersonneID;
    
    SELECT CONCAT('Administrateur ', v_matricule, ' suspendu avec succès') AS resultat;
END$$

--  Créer un REER pour un client
DROP PROCEDURE IF EXISTS creer_reer$$
CREATE PROCEDURE creer_reer(
    IN p_clientPersonneID INT,
    IN p_vendeurPersonneID INT,
    IN p_produitInvestissementID INT,
    IN p_tauxInteret DECIMAL(5,2),
    IN p_montantInitial DECIMAL(12,2),
    IN p_terme INT,
    OUT p_numSeq INT
)
BEGIN
    DECLARE v_nas VARCHAR(11);
    
    -- Récupérer le NAS du client pour le message
    SELECT NAS INTO v_nas
    FROM PERSONNE
    WHERE personneID = p_clientPersonneID;
    
    -- Insérer le PRODUIT 
    INSERT INTO PRODUIT (
        personneID_client,
        dateAchat,
        personneID_vendeur,
        produitInvestissementID,
        statut,
        montantActuel,
        typeSpecialise
    ) VALUES (
        p_clientPersonneID,
        CURDATE(),
        p_vendeurPersonneID,
        p_produitInvestissementID,
        'actif',
        p_montantInitial,
        'REER'
    );
    
    SELECT MAX(numSeq) INTO p_numSeq
    FROM PRODUIT
    WHERE personneID_client = p_clientPersonneID;
    
    -- Insérer le REER
    INSERT INTO REER (
        personneID_client,
        numSeq,
        tauxInteret,
        montantInitial,
        terme
    ) VALUES (
        p_clientPersonneID,
        p_numSeq,
        p_tauxInteret,
        p_montantInitial,
        p_terme
    );
    
    SELECT p_numSeq AS numSeqReer,
           p_clientPersonneID AS clientID,
           v_nas AS clientNAS,
           p_montantInitial AS montantInitial,
           'REER créé avec succès' AS message;
END$$

-- Créer une AV pour un client
DROP PROCEDURE IF EXISTS creer_av$$
CREATE PROCEDURE creer_av(
    IN p_clientPersonneID INT,
    IN p_vendeurPersonneID INT,
    IN p_produitInvestissementID INT,
    IN p_fraisMensuels DECIMAL(10,2),
    IN p_montantAssure DECIMAL(12,2),
    OUT p_numSeq INT
)
BEGIN
    DECLARE v_nas VARCHAR(11);
    
    SELECT NAS INTO v_nas
    FROM PERSONNE
    WHERE personneID = p_clientPersonneID;
    
    INSERT INTO PRODUIT (
        personneID_client,
        dateAchat,
        personneID_vendeur,
        produitInvestissementID,
        statut,
        montantActuel,
        typeSpecialise
    ) VALUES (
        p_clientPersonneID,
        CURDATE(),
        p_vendeurPersonneID,
        p_produitInvestissementID,
        'actif',
        p_montantAssure,
        'AV'
    );
    
    SELECT MAX(numSeq) INTO p_numSeq
    FROM PRODUIT
    WHERE personneID_client = p_clientPersonneID;
    
    INSERT INTO AV (
        personneID_client,
        numSeq,
        fraisMensuels,
        montantAssure
    ) VALUES (
        p_clientPersonneID,
        p_numSeq,
        p_fraisMensuels,
        p_montantAssure
    );
    
    SELECT p_numSeq AS numSeqAV,
           p_clientPersonneID AS clientID,
           v_nas AS clientNAS,
           p_montantAssure AS montantAssure,
           'AV créée avec succès' AS message;
END$$


-- Créer une attestation AMF
DROP PROCEDURE IF EXISTS creer_attestation_amf$$
CREATE PROCEDURE creer_attestation_amf(
    IN p_personneID INT,
    IN p_numIdentifAMF VARCHAR(50),
    IN p_dateObtention DATE,
    OUT p_attestationID INT
)
BEGIN
    DECLARE v_typePersonne VARCHAR(20);
    
    -- Vérifier que c'est bien un vendeur ou un administrateur
    SELECT typePersonne INTO v_typePersonne
    FROM PERSONNE
    WHERE personneID = p_personneID;
    
    IF v_typePersonne NOT IN ('vendeur', 'administrateur') THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'L''attestation AMF ne concerne que les vendeurs et administrateurs';
    END IF;
    
    INSERT INTO ATTESTATION_AMF (
        personneID,
        numIdentifAMF,
        dateObtention,
        dateExpiration
    ) VALUES (
        p_personneID,
        p_numIdentifAMF,
        p_dateObtention,
        DATE_ADD(p_dateObtention, INTERVAL 3 YEAR)
    );
    
    SET p_attestationID = LAST_INSERT_ID();
    
    SELECT p_attestationID AS attestationID,
           p_numIdentifAMF AS numIdentifAMF,
           DATE_ADD(p_dateObtention, INTERVAL 3 YEAR) AS dateExpiration,
           'Attestation AMF créée (valide 3 ans)' AS message;
END$$

-- Créer un contrôle de sécurité
DROP PROCEDURE IF EXISTS creer_controle_securite$$
CREATE PROCEDURE creer_controle_securite(
    IN p_personneID INT,
    IN p_coteCredit VARCHAR(50),
    IN p_resultatCasier VARCHAR(255),
    IN p_statutControle VARCHAR(20),
    OUT p_controleID INT
)
BEGIN
    -- Insérer le contrôle 
    INSERT INTO CONTROLE_SECURITE (
        personneID,
        dateControle,
        coteCredit,
        resultatCasier,
        statutControle,
        dateExpiration
    ) VALUES (
        p_personneID,
        CURDATE(),
        p_coteCredit,
        p_resultatCasier,
        p_statutControle,
        DATE_ADD(CURDATE(), INTERVAL 1 YEAR)
    );
    
    SET p_controleID = LAST_INSERT_ID();
    
    SELECT p_controleID AS controleID,
           p_statutControle AS statut,
           DATE_ADD(CURDATE(), INTERVAL 1 YEAR) AS dateExpiration,
           'Contrôle de sécurité créé (valide 1 an)' AS message;
END$$

--Créer une inscription à l'ordre professionnel
DROP PROCEDURE IF EXISTS creer_inscription_ordre$$
CREATE PROCEDURE creer_inscription_ordre(
    IN p_adminPersonneID INT,
    IN p_numOrdre VARCHAR(50),
    IN p_qualificationID INT,
    OUT p_inscriptionID INT
)
BEGIN
    INSERT INTO INSCRIPTION_ORDRE (
        personneID_admin,
        numOrdre,
        qualificationID,
        dateInscription,
        dateExpiration,
        statut
    ) VALUES (
        p_adminPersonneID,
        p_numOrdre,
        p_qualificationID,
        CURDATE(),
        DATE_ADD(CURDATE(), INTERVAL 1 YEAR),
        'actif'
    );
    
    SET p_inscriptionID = LAST_INSERT_ID();
    
    SELECT p_inscriptionID AS inscriptionID,
           p_numOrdre AS numOrdre,
           DATE_ADD(CURDATE(), INTERVAL 1 YEAR) AS dateExpiration,
           'Inscription à l''ordre créée (valide 1 an)' AS message;
END$$