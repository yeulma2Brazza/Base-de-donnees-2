-- ================================================================
-- RAPPORT 1 : RAPPORT TRIMESTRIEL SUR LES AUTORISATIONS D'EXERCER
-- ================================================================
SELECT 
    -- Informations de base
    p.personneID,
    p.NAS,
    CONCAT(p.prenom, ' ', p.nom) AS nom_complet,
    p.typePersonne,
    
    -- Informations spécifiques administrateur
    CASE 
        WHEN a.matricule IS NOT NULL THEN a.matricule
        ELSE '-'
    END AS matricule,
    CASE 
        WHEN a.statut IS NOT NULL THEN a.statut
        WHEN v.statut IS NOT NULL THEN v.statut
        ELSE '-'
    END AS statut,
    
    -- === ATTESTATION AMF ===
    att.numIdentifAMF,
    att.dateObtention AS att_dateObtention,
    att.dateExpiration AS att_dateExpiration,
    att.joursRestants AS att_joursRestants,
    att.description AS att_statut,
    CASE 
        WHEN att.dateExpiration < CURDATE() THEN 'EXPIRÉ'
        WHEN att.joursRestants <= 90 THEN 'À RENOUVELER (< 90 jours)'
        ELSE 'VALIDE'
    END AS att_alerte,
    
    -- === INSCRIPTION ORDRE (administrateurs seulement) ===
    CASE 
        WHEN io.numOrdre IS NOT NULL THEN io.numOrdre
        ELSE '-'
    END AS ordre_numero,
    CASE 
        WHEN q.nom IS NOT NULL THEN q.nom
        ELSE '-'
    END AS ordre_qualification,
    CASE 
        WHEN io.dateInscription IS NOT NULL THEN io.dateInscription
        ELSE NULL
    END AS ordre_dateInscription,
    CASE 
        WHEN io.dateExpiration IS NOT NULL THEN io.dateExpiration
        ELSE NULL
    END AS ordre_dateExpiration,
    CASE 
        WHEN io.dateExpiration IS NOT NULL THEN DATEDIFF(io.dateExpiration, CURDATE())
        ELSE NULL
    END AS ordre_joursRestants,
    CASE 
        WHEN io.statut IS NOT NULL THEN io.statut
        ELSE '-'
    END AS ordre_statut,
    CASE 
        WHEN io.dateExpiration IS NULL THEN '-'
        WHEN io.dateExpiration < CURDATE() THEN 'EXPIRÉ'
        WHEN DATEDIFF(io.dateExpiration, CURDATE()) <= 30 THEN 'À RENOUVELER (< 30 jours)'
        ELSE 'VALIDE'
    END AS ordre_alerte,
    
    -- === CONTRÔLE SÉCURITÉ ===
    cs.dateControle AS securite_dateControle,
    cs.dateExpiration AS securite_dateExpiration,
    DATEDIFF(cs.dateExpiration, CURDATE()) AS securite_joursRestants,
    cs.statutControle AS securite_statut,
    cs.coteCredit AS securite_coteCredit,
    CASE 
        WHEN cs.resultatCasier IS NOT NULL THEN 
            CASE 
                WHEN LENGTH(cs.resultatCasier) > 50 THEN CONCAT(SUBSTRING(cs.resultatCasier, 1, 47), '...')
                ELSE cs.resultatCasier
            END
        ELSE '-'
    END AS securite_casier,
    CASE 
        WHEN cs.dateExpiration < CURDATE() THEN 'EXPIRÉ'
        WHEN DATEDIFF(cs.dateExpiration, CURDATE()) <= 30 THEN 'À RENOUVELER (< 30 jours)'
        WHEN cs.statutControle = 'échoué' THEN 'ÉCHEC'
        ELSE 'VALIDE'
    END AS securite_alerte,
    
    -- === FONDS GÉRÉS (administrateurs seulement) ===
    CASE 
        WHEN p.typePersonne = 'administrateur' THEN
            COALESCE(
                (SELECT COUNT(*)
                 FROM ASSIGNATION_FOND af
                 WHERE af.personneID_admin = a.personneID
                   AND af.statut = 'actif'),
                0
            )
        ELSE NULL
    END AS nb_fonds_geres,
    
    -- === RISQUE GLOBAL ===
    CASE 
        -- Risque CRITIQUE : au moins un élément expiré ou échoué
        WHEN att.dateExpiration < CURDATE() 
             OR (io.dateExpiration IS NOT NULL AND io.dateExpiration < CURDATE())
             OR cs.dateExpiration < CURDATE()
             OR cs.statutControle = 'échoué' 
        THEN 'CRITIQUE - SUSPENSION REQUISE'
        
        -- Risque ATTENTION : au moins un élément à renouveler bientôt
        WHEN att.joursRestants <= 90
             OR (io.dateExpiration IS NOT NULL AND DATEDIFF(io.dateExpiration, CURDATE()) <= 30)
             OR DATEDIFF(cs.dateExpiration, CURDATE()) <= 30
        THEN 'ATTENTION - RENOUVELLEMENT REQUIS'
        
        -- Tout est OK
        ELSE 'OK'
    END AS risque_global,
    
    -- === ACTIONS RECOMMANDÉES ===
    CASE 
        WHEN att.dateExpiration < CURDATE() THEN 'Renouveler attestation AMF immédiatement'
        WHEN io.dateExpiration IS NOT NULL AND io.dateExpiration < CURDATE() THEN 'Renouveler inscription ordre immédiatement'
        WHEN cs.dateExpiration < CURDATE() THEN 'Effectuer contrôle sécurité immédiatement'
        WHEN cs.statutControle = 'échoué' THEN 'Résoudre problème de sécurité'
        WHEN att.joursRestants <= 90 THEN CONCAT('Planifier renouvellement AMF dans ', att.joursRestants, ' jours')
        WHEN io.dateExpiration IS NOT NULL AND DATEDIFF(io.dateExpiration, CURDATE()) <= 30 
        THEN CONCAT('Planifier renouvellement ordre dans ', DATEDIFF(io.dateExpiration, CURDATE()), ' jours')
        WHEN DATEDIFF(cs.dateExpiration, CURDATE()) <= 30 
        THEN CONCAT('Planifier contrôle sécurité dans ', DATEDIFF(cs.dateExpiration, CURDATE()), ' jours')
        ELSE 'Aucune action requise'
    END AS action_recommandee

FROM PERSONNE p

-- Joindre ADMINISTRATEUR si applicable
LEFT JOIN ADMINISTRATEUR a ON p.personneID = a.personneID

-- Joindre VENDEUR si applicable
LEFT JOIN VENDEUR v ON p.personneID = v.personneID

-- Joindre la dernière attestation AMF
LEFT JOIN (
    SELECT att1.*
    FROM ATTESTATION_AMF att1
    INNER JOIN (
        SELECT personneID, MAX(attestationID) AS max_id
        FROM ATTESTATION_AMF
        GROUP BY personneID
    ) att2 ON att1.personneID = att2.personneID 
          AND att1.attestationID = att2.max_id
) att ON att.personneID = p.personneID

-- Joindre la dernière inscription ordre (seulement pour administrateurs)
LEFT JOIN (
    SELECT io1.*
    FROM INSCRIPTION_ORDRE io1
    INNER JOIN (
        SELECT personneID_admin, MAX(inscriptionID) AS max_id
        FROM INSCRIPTION_ORDRE
        GROUP BY personneID_admin
    ) io2 ON io1.personneID_admin = io2.personneID_admin 
          AND io1.inscriptionID = io2.max_id
) io ON io.personneID_admin = p.personneID

LEFT JOIN QUALIFICATION q ON io.qualificationID = q.qualifID

-- Joindre le dernier contrôle sécurité
LEFT JOIN (
    SELECT cs1.*
    FROM CONTROLE_SECURITE cs1
    INNER JOIN (
        SELECT personneID, MAX(controleID) AS max_id
        FROM CONTROLE_SECURITE
        GROUP BY personneID
    ) cs2 ON cs1.personneID = cs2.personneID 
          AND cs1.controleID = cs2.max_id
) cs ON cs.personneID = p.personneID

-- Filtrer seulement vendeurs et administrateurs
WHERE p.typePersonne IN ('administrateur', 'vendeur')

-- Trier par priorité de risque, puis par jours restants
ORDER BY 
    CASE 
        WHEN att.dateExpiration < CURDATE() 
             OR (io.dateExpiration IS NOT NULL AND io.dateExpiration < CURDATE())
             OR cs.dateExpiration < CURDATE()
             OR cs.statutControle = 'échoué' THEN 1
        WHEN att.joursRestants <= 90
             OR (io.dateExpiration IS NOT NULL AND DATEDIFF(io.dateExpiration, CURDATE()) <= 30)
             OR DATEDIFF(cs.dateExpiration, CURDATE()) <= 30 THEN 2
        ELSE 3
    END,
    att.joursRestants ASC,
    p.nom, p.prenom;


-- ==========================================================
-- RAPPORT 2 : RAPPORT MENSUEL D'IMPACT PAR TYPE DE PLACEMENT
-- ==========================================================
SELECT 
    -- Informations sur le produit d'investissement
    pi.prodInvestID,
    pi.nom AS type_placement,
    pi.typeComposition,
    CASE 
        WHEN zg.nom IS NOT NULL THEN zg.nom
        ELSE 'Canada (domestique)'
    END AS zone_geographique,
    
    -- Composition détaillée
    CONCAT(
        CASE WHEN pi.pctActionsCAN > 0 THEN CONCAT(pi.pctActionsCAN, '% actions CAN') ELSE '' END,
        CASE WHEN pi.pctActionsINT > 0 THEN CONCAT(IF(pi.pctActionsCAN > 0, ' + ', ''), pi.pctActionsINT, '% actions INT') ELSE '' END,
        CASE WHEN pi.pctObligationsCAN > 0 THEN CONCAT(IF(pi.pctActionsCAN > 0 OR pi.pctActionsINT > 0, ' + ', ''), pi.pctObligationsCAN, '% obl. CAN') ELSE '' END,
        CASE WHEN pi.pctObligationsINT > 0 THEN CONCAT(IF(pi.pctActionsCAN > 0 OR pi.pctActionsINT > 0 OR pi.pctObligationsCAN > 0, ' + ', ''), pi.pctObligationsINT, '% obl. INT') ELSE '' END
    ) AS composition_detaillee,
    
    -- === STATISTIQUES CLIENTS ===
    COUNT(DISTINCT p.personneID_client) AS nb_clients_total,
    
    -- Statistiques REER
    COUNT(DISTINCT CASE WHEN r.personneID_client IS NOT NULL THEN p.personneID_client END) AS nb_clients_reer,
    COALESCE(SUM(CASE WHEN r.personneID_client IS NOT NULL THEN p.montantActuel END), 0) AS montant_total_reer,
    COALESCE(
        AVG(CASE WHEN r.personneID_client IS NOT NULL THEN p.montantActuel END), 
        0
    ) AS montant_moyen_reer,
    
    -- Statistiques AV
    COUNT(DISTINCT CASE WHEN av.personneID_client IS NOT NULL THEN p.personneID_client END) AS nb_clients_av,
    COALESCE(SUM(CASE WHEN av.personneID_client IS NOT NULL THEN p.montantActuel END), 0) AS montant_total_av,
    COALESCE(
        AVG(CASE WHEN av.personneID_client IS NOT NULL THEN p.montantActuel END), 
        0
    ) AS montant_moyen_av,
    
    -- === TOTAUX GLOBAUX ===
    COALESCE(SUM(p.montantActuel), 0) AS montant_total_global,
    COALESCE(AVG(p.montantActuel), 0) AS montant_moyen_global,
    
    -- Part de marché (en nombre de clients)
    CONCAT(
        ROUND(
            COUNT(DISTINCT p.personneID_client) * 100.0 / 
            (SELECT COUNT(DISTINCT personneID_client) FROM PRODUIT WHERE statut = 'actif'),
            2
        ),
        '%'
    ) AS part_marche_clients,
    
    -- Part de marché (en montant)
    CONCAT(
        ROUND(
            COALESCE(SUM(p.montantActuel), 0) * 100.0 / 
            (SELECT SUM(montantActuel) FROM PRODUIT WHERE statut = 'actif'),
            2
        ),
        '%'
    ) AS part_marche_montant,
    
    -- === ADMINISTRATEUR GÉRANT ===
    a.matricule AS admin_matricule,
    CONCAT(pers.prenom, ' ', pers.nom) AS admin_nom_complet,
    a.statut AS admin_statut,
    
    -- Nombre total de fonds gérés par cet admin
    (
        SELECT COUNT(*)
        FROM ASSIGNATION_FOND af2
        WHERE af2.personneID_admin = a.personneID
          AND af2.statut = 'actif'
    ) AS admin_nb_fonds_total,
    
    -- === ÉVALUATION DU RISQUE ===
    CASE 
        WHEN a.statut != 'actif' THEN 'RISQUE CRITIQUE - Admin non actif'
        WHEN COUNT(DISTINCT p.personneID_client) > 100 THEN 'IMPACT CRITIQUE - Plus de 100 clients'
        WHEN COALESCE(SUM(p.montantActuel), 0) > 5000000 THEN 'IMPACT MAJEUR - Plus de 5M$'
        WHEN COUNT(DISTINCT p.personneID_client) > 50 THEN 'IMPACT MODÉRÉ - Plus de 50 clients'
        WHEN COALESCE(SUM(p.montantActuel), 0) > 1000000 THEN 'IMPACT MODÉRÉ - Plus de 1M$'
        ELSE 'IMPACT FAIBLE'
    END AS niveau_impact,
    
    -- === RECOMMANDATIONS ===
    CASE 
        WHEN a.statut != 'actif' THEN 
            CONCAT('URGENT: Réassigner immédiatement les ', COUNT(DISTINCT p.personneID_client), ' clients à un autre administrateur')
        WHEN COUNT(DISTINCT p.personneID_client) > 100 THEN 
            'ATTENTION: Nombre de clients élevé - prévoir plan de contingence'
        WHEN COALESCE(SUM(p.montantActuel), 0) > 5000000 THEN 
            'ATTENTION: Montant élevé - surveillance rapprochée requise'
        WHEN COUNT(DISTINCT p.personneID_client) = 0 THEN 
            'INFO: Aucun client actif sur ce produit'
        ELSE 'Situation normale - surveillance standard'
    END AS recommandation

FROM PRODUIT_INVESTISSEMENT pi

-- Joindre les produits clients actifs
LEFT JOIN PRODUIT p ON p.produitInvestissementID = pi.prodInvestID 
                    AND p.statut = 'actif'

-- Identifier le type de produit (REER ou AV)
LEFT JOIN REER r ON (r.personneID_client = p.personneID_client AND r.numSeq = p.numSeq)
LEFT JOIN AV av ON (av.personneID_client = p.personneID_client AND av.numSeq = p.numSeq)

-- Joindre la zone géographique si applicable
LEFT JOIN ZONE_GEOGRAPHIQUE zg ON pi.zoneGeographiqueID = zg.zoneID

-- Joindre l'assignation active et l'administrateur
LEFT JOIN ASSIGNATION_FOND af ON af.produitInvestissementID = pi.prodInvestID 
                               AND af.statut = 'actif'
LEFT JOIN ADMINISTRATEUR a ON a.personneID = af.personneID_admin
LEFT JOIN PERSONNE pers ON a.personneID = pers.personneID

-- Seulement les produits d'investissement actifs
WHERE pi.statut = 'actif'

GROUP BY 
    pi.prodInvestID, 
    pi.nom, 
    pi.typeComposition,
    pi.pctActionsCAN,
    pi.pctActionsINT,
    pi.pctObligationsCAN,
    pi.pctObligationsINT,
    zg.nom,
    a.personneID,
    a.matricule,
    pers.nom,
    pers.prenom,
    a.statut

-- Trier par impact (montant décroissant)
ORDER BY 
    montant_total_global DESC,
    nb_clients_total DESC;


-- ====================================
-- REQUÊTES UTILITAIRES ADDITIONNELLES
-- ====================================

-- Statistiques générales du système
SELECT 
    'Clients' AS type,
    COUNT(*) AS nombre,
    '-' AS statut_actif
FROM CLIENT
UNION ALL
SELECT 
    'Vendeurs' AS type,
    COUNT(*) AS nombre,
    CAST(SUM(CASE WHEN statut = 'actif' THEN 1 ELSE 0 END) AS CHAR) AS statut_actif
FROM VENDEUR
UNION ALL
SELECT 
    'Administrateurs' AS type,
    COUNT(*) AS nombre,
    CAST(SUM(CASE WHEN statut = 'actif' THEN 1 ELSE 0 END) AS CHAR) AS statut_actif
FROM ADMINISTRATEUR
UNION ALL
SELECT 
    'Produits actifs' AS type,
    COUNT(*) AS nombre,
    '-' AS statut_actif
FROM PRODUIT WHERE statut = 'actif'
UNION ALL
SELECT 
    'Produits d''investissement' AS type,
    COUNT(*) AS nombre,
    CAST(SUM(CASE WHEN statut = 'actif' THEN 1 ELSE 0 END) AS CHAR) AS statut_actif
FROM PRODUIT_INVESTISSEMENT;