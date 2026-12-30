extends SceneTree
func _initialize():
	run.call_deferred()

func step(game):
	game.simulate()
	RenderingServer.force_draw(false)

func settle(game):
	while game.busy or game.commands.size():
		step(game)
	await process_frame
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)

func run():
	var game=load("res://main.tscn").instantiate()
	game.save_path="user://smoke-%d.cfg"%Time.get_ticks_usec()
	var display:=SubViewport.new()
	display.size=Vector2i(720,1280)
	display.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(display)
	display.add_child(game)
	game.set_process(false)
	await process_frame
	await settle(game)
	display.get_texture().get_image().save_png("user://pigment-start.png")
	game.press(game.center+Vector2.RIGHT*90)
	for i in range(1,121):
		game.move(game.center+Vector2.RIGHT.rotated(i*TAU/48)*90)
		if i%2==0: step(game)
	game.release(game.center-Vector2.RIGHT*90)
	await settle(game)
	display.get_texture().get_image().save_png("user://pigment-swirl.png")
	var mixed=game.buffers[game.current].get_texture().get_image()
	game.press(Vector2(635,75))
	await settle(game)
	var clear=game.buffers[game.current].get_texture().get_image()
	game.press(Vector2(532,75))
	await settle(game)
	var restored=game.buffers[game.current].get_texture().get_image()
	print("Clear: ",clear.is_invisible()," Undo: ",mixed.get_data()==restored.get_data())
	var ok=clear.is_invisible() and mixed.get_data()==restored.get_data()
	for pair in [[2,4],[0,2],[4,0]]:
		game.press(Vector2(635,75))
		for j in 2:
			game.press(game.swatch(pair[j]))
			game.release(game.center+Vector2(74*(2*j-1),0))
		await settle(game)
		game.press(game.center-Vector2(100,0))
		for i in 61:
			game.move(game.center-Vector2(100*cos(i*PI/10),0))
			step(game)
		game.release(game.center-Vector2(100,0))
		await settle(game)
		var photo=display.get_texture().get_image()
		photo.save_png("user://pigment-pair%d.png"%pair[0])
		var xy=Vector2i(game.center*Vector2(photo.get_size())/Vector2(720,1280))
		var c=photo.get_pixelv(xy)
		print(pair," center ",c)
		if pair[0]==2: ok=ok and c.g>c.r and c.g>c.b
		elif pair[0]==0: ok=ok and c.r>c.g and c.g>c.b
		else: ok=ok and c.b>c.g and c.r>c.g
	var before=game.buffers[game.current].get_texture().get_image()
	game.press(Vector2(360,168))
	await settle(game)
	for i in 6:
		if i>0:
			game.press(Vector2(600,240))
			await settle(game)
		game.evaluate_mix()
		ok=ok and not game.won
		for attempt in 3:
			var direction=1 if (attempt+int(i==3 or i==4))%2==0 else -1
			game.press(game.center-Vector2(95*direction,0))
			for j in 41:
				game.move(game.center-Vector2(95*direction*cos(j*PI/10),28*sin(j*PI/5)))
				step(game)
			game.release(game.last)
			await settle(game)
			print("Attempt ",attempt," ",game.score)
			if game.won: break
		print("Challenge ",i+1," ",game.score)
		if i==0: display.get_texture().get_image().save_png("user://pigment-match.png")
		ok=ok and game.won
	game.press(Vector2(160,170))
	await settle(game)
	var after=game.buffers[game.current].get_texture().get_image()
	print("Free play restored ",before.get_data()==after.get_data())
	ok=ok and before.get_data()==after.get_data()
	game.press(Vector2(600,166))
	await settle(game)
	await process_frame
	await settle(game)
	display.get_texture().get_image().save_png("user://pigment-album.png")
	game.press(game.album_tile(0).get_center())
	await settle(game)
	ok=ok and not game.album and not game.challenge and game.unlocked.size()==6 and after.get_data()!=game.buffers[game.current].get_texture().get_image().get_data()
	game.press(Vector2(431,75))
	ok=ok and game.muted and not game.rub.playing
	var fresh=load("res://main.tscn").instantiate()
	fresh.save_path=game.save_path
	fresh.load_collection()
	print("Reloaded ",fresh.unlocked," mute ",fresh.muted)
	ok=ok and fresh.unlocked.size()==6 and fresh.muted
	fresh.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.muted=false
	for i in range(1,7):
		game.press(game.material_tile(i).get_center())
		game.press(Vector2(635,75))
		for j in 3:
			game.press(game.swatch(j*2))
			game.release(game.center+Vector2.RIGHT.rotated(2.094*j)*80)
		await settle(game)
		game.press(game.center+Vector2.RIGHT*75)
		for j in 32:
			game.move(game.center+Vector2.RIGHT.rotated(j*0.15)*75)
			step(game)
		ok=ok and game.rub.playing
		game.release(game.last)
		await settle(game)
		display.get_texture().get_image().save_png("user://pigment-%d.png"%i)
		ok=ok and game.medium==i
	print("Passed ",ok)
	quit(0 if ok else 1)
