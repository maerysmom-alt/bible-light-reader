# Cours « Comprendre la Bible »

Source : dossier Drive `1V46Krjb-bjDl7fQOuymlNx1x4tK0bPwA` (50 PDF). Aucun PDF n'est livré : le texte est extrait en chapitres, les tableaux, schémas, encadrés et diapositives sont recadrés en WebP dans `public/courses/<slug>/`.

1. Télécharger le PDF dans `<work>/pdf/<id Drive>.pdf` (`<work>` = `/tmp/courses` par défaut).
2. `python3 scripts/courses/import-course.py scripts/courses/configs/<slug>.json` → `<work>/out/<slug>.json` + visuels.
3. `python3 scripts/courses/make-sql.py <horodatage> <groupe> <slug>…` → `supabase/migrations/<horodatage>_courses_<groupe>.sql` (à rejouer en production).
4. `python3 scripts/courses/load-db.py <slug>…` charge les mêmes lignes dans la base courante (clé de service lue dans l'environnement).
5. Ajouter l'identifiant (uuid5 du slug, affiché par les scripts) dans `courses: [...]` de `src/lib/disciplines.ts`.

Réglages utiles d'un fichier `configs/<slug>.json` : `chapter` (`tiers`, `re`, `pages`, `at`), `skip`, `columns`, `sidebar` (encadrés en marge → blocs `> `), `mode` (`text`, `ocr`, `slides`, `pageimg`), `merge_below`, `dropch`, `keeprun`, `strip`.

## État au 19 décembre 2026

Intégrés (27 cours, 23 disciplines) : voir `configs/`.

Restent à intégrer :
- Très gros livres : ABC de théologie chrétienne (Ryrie, 5 320 p.), Introduction à la théologie (Paul Enns, 1 877 p.), 1 kilo de culture générale (1 765 p.), Lectures de la Bible Ier-XVe siècle (657 p.), Introduction à la théologie chrétienne (Wiley, 499 p.), Symboles bibliques (Cocagnac, 401 p.).
- Livres numérisés en images, à passer en reconnaissance de texte : Esquisse de théologie biblique (516 p.), Manuel d'archéologie chrétienne (Leclercq, 606 p.).
- Divers : Les expressions de la Bible (90 p.), Bulletin Dei Verbum 108-109 (67 p., mise en page magazine), Directives Sources chrétiennes (104 p.), extraits Numilog (Vaganay, Barrois, Léon-Dufour), extrait « Archéologie de la Bible hébraïque », fiche de cours Louvain (3 p.), FP-2020press (illisible tel quel).
- Déjà présents avant ce lot : Focant (2 exemplaires identiques), Jean Ollé, Hermineutique-B, Interprétation biblique, Critique textuelle (Massaux).
- Disciplines encore sans cours : syntaxe, étymologie, lexicographie, pragmatique, théologie biblique, théologie systématique, théologie historique, démonologie, catéchèse, parénèse, archéologie, chronologie, sociologie.
