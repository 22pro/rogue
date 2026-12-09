extends Node

var db := Content.new()


func _ready() -> void:
	db.load_all()
	for err in db.errors:
		push_error(err)
