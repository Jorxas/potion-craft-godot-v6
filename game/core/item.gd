class_name Item
extends RefCounted
## Objet manipulable : ingrédient (selon son état), bouteille, outil (couteau, pilon, cuillère, cruche, arrosoir), graine.

var id := ""
var type := ""             # ing · bottle · knife · pestle · spoon · jug · can · seed
var data := {}
var obj: Node3D
var holder := ""           # "" · player · clone · spell · npc
var container = null       # Slot
var entry: Inter
var dead := false
var reserved := false
var for_sale := false
var at_home := false
var just_filled := false
var cork_mesh: Node3D
var parts := {}            # pièces d'une bouteille (liquide, bouchon, inclusions…)
var model: Node3D          # modèle visible d'un ingrédient (reconstruit quand l'état change)
