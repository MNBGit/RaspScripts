#!/bin/bash

# Fichier de sortie
output_file="domaines.txt"

# Fonction pour vérifier la disponibilité d'un domaine avec whois
check_domain() {
    local domain=$1
    if whois "$domain" | grep -q "No match for"; then
        echo "$domain" >> disponibles.txt
    else
        echo "$domain" >> indisponibles.txt
    fi
}

# Générer toutes les combinaisons de domaines de 2 lettres
for char1 in {a..z}; do
    for char2 in {a..z}; do
        domain="${char1}${char2}.lu"
        check_domain "$domain"
        # Attendre 1 seconde avant la prochaine requête
        sleep 1
    done
done

# Combiner les résultats dans le fichier de sortie
echo "Domaines disponibles :" > "$output_file"
cat disponibles.txt >> "$output_file"
echo -e "\nDomaines indisponibles :" >> "$output_file"
cat indisponibles.txt >> "$output_file"

# Supprimer les fichiers temporaires
rm disponibles.txt indisponibles.txt

echo "Les résultats ont été enregistrés dans $output_file"
