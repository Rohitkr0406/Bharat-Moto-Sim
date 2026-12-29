extends SceneTree

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	var gen := preload("res://tools/PatnaRecipes.gd")
	for free in [false,true]:
		var data := gen.bake(free)
		var path := "res://assets/patna_%d.bin" % int(free)
		var file := FileAccess.open_compressed(path,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
		file.store_var(data)
		file.close()
		print("RECIPE ",path, " chunks=",data.chunks.size()," ", data.stats.patna_t3_stats)
	quit()
