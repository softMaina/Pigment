extends Node2D

const INK = Color("392f46")
const MUTED = Color("857680")
const PAPER = Color("faf2e8")
const COLORS = ["fa3544","ff741c","ffd51a","0ab864","1575fb","9146e5","30273c","fffdf6"]
const DYES = [Vector3.RIGHT, Vector3(0.5,0.5,0), Vector3.UP, Vector3(0,0.5,0.5), Vector3(0,0,1), Vector3(0.5,0,0.5), Vector3.ONE, Vector3.ZERO]
const FLOW = preload("res://flow.gdshader")
const BOWL = preload("res://bowl.gdshader")
const FONT = preload("res://Fredoka.ttf")
const SIZE = 580.0
const MEDIA = ["Cream","Powder","Watercolor","Metallic","Glitter","Slime","Kinetic sand"]
# Name, target chip, first and second palette indices, fraction of second dye.
const LEVELS = [
	["Tangerine","ff6709",0,2,0.5],
	["Leaf","05b857",2,4,0.5],
	["Violet","873cdb",4,0,0.5],
	["Blush","fca7a9",0,7,0.58],
	["Lagoon","0998a0",4,3,0.64],
	["Lilac","bd93e9",5,7,0.45]
]
const PASS_SCORE = 80
var medium := 0
var challenge := false
var level := 0
var score := 0
var won := false
var saved_paint: Image
var saved_history: Array[Image] = []
var saved_drops := 0
var saved_medium := 0
var center := Vector2(360,561)
var tray_y := 1030.0
var album := false
var unlocked: Array = []
var muted := false
var save_path := "user://collection.cfg"
@onready var rub := AudioStreamPlayer.new()
@onready var pop := AudioStreamPlayer.new()
var wet := preload("res://wet.wav").duplicate() as AudioStreamWAV
var dry := preload("res://dry.wav").duplicate() as AudioStreamWAV
var sustain := 0.0
var intensity := 0.0
var bowl: ColorRect
var surface: ShaderMaterial
var buffers: Array[SubViewport] = []
var brush := 0.48
var selected := -1
var pointer := -2
var last := Vector2.ZERO
var mode := ""
var commands := []
var history: Array[Image] = []
var current := -1
var busy := false
var drops := 0
var pristine := true
var overlay: Node2D

func _ready():
	load_collection()
	for clip in [wet,dry]:
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_end=roundi(clip.get_length()*clip.mix_rate)
	add_child(rub)
	add_child(pop)
	pop.stream=preload("res://pop.wav")
	pop.volume_db=-10
	rub.volume_db=-60
	for i in 2:
		var view := SubViewport.new()
		view.size = Vector2i(640,640)
		view.transparent_bg = true
		view.disable_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(view)
		var rect := ColorRect.new()
		rect.size = view.size
		var mat := ShaderMaterial.new()
		mat.shader = FLOW
		rect.material = mat
		view.add_child(rect)
		buffers.append(view)
	bowl = ColorRect.new()
	bowl.size = Vector2.ONE*SIZE
	surface = ShaderMaterial.new()
	surface.shader = BOWL
	bowl.material = surface
	bowl.visible = false
	add_child(bowl)
	overlay = Node2D.new()
	add_child(overlay)
	overlay.draw.connect(draw_tip)
	get_viewport().size_changed.connect(layout)
	layout()
	commands.append([0])

func layout():
	var s := get_viewport_rect().size
	position = Vector2((s.x-720)/2,(s.y-1280)*0.5)
	bowl.position = center-bowl.size/2
	queue_redraw()

func simulate():
	if busy or commands.is_empty(): return
	var op: Array = commands.pop_front()
	if op[0] == 6:
		if op[1]:
			saved_paint=buffers[current].get_texture().get_image()
			saved_history=history.duplicate()
			history.clear()
			queue_redraw()
			return
		history=saved_history.duplicate()
		saved_history.clear()
		history.append(saved_paint)
		saved_paint=null
		op=[4]
	if op[0] == 7:
		history.clear()
		queue_redraw()
		return
	if op[0] == 8:
		if challenge and not won and op[1]==level: evaluate_mix()
		return
	if op[0] == 5:
		history.append(buffers[current].get_texture().get_image())
		if history.size()>10: history.pop_front()
		queue_redraw()
		return
	var next := 1-current if current>=0 else 0
	var view := buffers[next]
	var mat := view.get_child(0).material as ShaderMaterial
	mat.set_shader_parameter("action",op[0])
	mat.set_shader_parameter("medium",medium)
	if op[0] == 4:
		if history.is_empty(): return
		mat.set_shader_parameter("previous",ImageTexture.create_from_image(history.pop_back()))
		queue_redraw()
	elif current>=0:
		mat.set_shader_parameter("previous",buffers[current].get_texture())
	if op[0] in [1,2]:
		mat.set_shader_parameter("tip",op[1])
		mat.set_shader_parameter("radius",op[2])
		if op[0]==1: mat.set_shader_parameter("pigment",op[3] if op[3] is Vector3 else DYES[op[3]])
		else:
			var strokes := PackedVector4Array()
			strokes.append(Vector4(op[1].x,op[1].y,op[3].x,op[3].y))
			while strokes.size()<8 and commands.size() and commands[0][0]==2:
				var step: Array = commands.pop_front()
				strokes.append(Vector4(step[1].x,step[1].y,step[3].x,step[3].y))
			mat.set_shader_parameter("steps",strokes.size())
			strokes.resize(8)
			mat.set_shader_parameter("path",strokes)
	busy = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	mat.set_shader_parameter("previous",null)
	current = next
	surface.set_shader_parameter("film",view.get_texture())
	bowl.visible = not album
	busy = false

func _process(dt):
	simulate()
	sustain=maxf(0,sustain-dt)
	if rub.playing:
		var target:float=-20+intensity*12 if sustain>0 and not muted else -60
		rub.volume_db=move_toward(rub.volume_db,target,dt*(440 if target>rub.volume_db else 210))
		if rub.volume_db<=-59 and sustain<=0: rub.stop()

func box(rect: Rect2, radius: int, color: Color):
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	draw_style_box(style,rect)

func label(at: Vector2, words: String, size: int, color:=INK, width:=-1.0):
	draw_string(FONT,at,words,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,size,color)

func swatch(i) -> Vector2:
	if challenge: return Vector2(90 if i==LEVELS[level][2] else 188,tray_y+66)
	return Vector2(76+81*i,tray_y+66)

func _draw():
	draw_rect(Rect2(-3000,-3000,6720,7280),PAPER)
	for y in range(-600,2000,32):
		for x in range(-600,1400,32):
			draw_circle(Vector2(x,y),1.4,Color("ebded2"),true,-1,true)
	if not album:
		for i in 32:
			draw_circle(center+Vector2(0,16),SIZE*0.5-1+i,Color(0.31,0.19,0.12,0.008*(1-i/32.0)),true,-1,true)
		draw_circle(center+Vector2(0,7),SIZE*0.5,Color("d7c8bb"),true,-1,true)
	# Three overlapping dabs form the studio mark.
	for i in 3:
		draw_circle([Vector2(65,86),Vector2(95,86),Vector2(80,59)][i],21,Color(COLORS[[0,4,2][i]],0.91),true,-1,true)
	label(Vector2(131,101),"Pigment",66)
	box(Rect2(44,137,632,68),34,Color("ede1d7"))
	draw_circle(Vector2(431,75),42,Color.WHITE,true,-1,true)
	draw_colored_polygon(PackedVector2Array([Vector2(406,67),Vector2(416,67),Vector2(430,55),Vector2(430,95),Vector2(416,83),Vector2(406,83)]),INK)
	if muted:
		for signum in [-1,1]:
			draw_line(Vector2(437,75-8*signum),Vector2(453,75+8*signum),INK,4,true)
	else:
		for r in [13,23]: draw_arc(Vector2(427,75),r,-0.78,0.78,22,INK,4,true)
	for i in 3:
		var active := i==(2 if album else int(challenge))
		if active: box(Rect2(48+i*210,141,204,60),30,INK)
		label(Vector2(48+i*210,181),["Free play","Challenges","Collection"][i],29,Color.WHITE if active else INK,204)
	if album:
		draw_album()
		return
	if challenge:
		var goal: Array=LEVELS[level]
		draw_circle(Vector2(63,241),23,Color(goal[1]),true,-1,true)
		label(Vector2(101,251),"%d/6   %s"%[level+1,goal[0]],29)
		label(Vector2(330,251),"Matched!" if won else "%d%% / %d%%"%[score,PASS_SCORE],28,Color("197455") if won else INK,202)
		box(Rect2(551,215,127,51),25,Color("21765e") if won else Color("ebddcf"))
		label(Vector2(551,250),"Next" if won else "Skip",28,Color.WHITE if won else INK,127)
	else:
		label(Vector2(0,251),"Stir the paint or drag in a color",29,INK,720)
	for i in MEDIA.size():
		var tile:=material_tile(i)
		box(tile,31,INK if medium==i else Color("fffdfa"))
		label(tile.position+Vector2(0,41),MEDIA[i],28,Color.WHITE if medium==i else INK,tile.size.x)
	for x in [532,635]:
		draw_circle(Vector2(x,78),42,Color("e9dbcf"),true,-1,true)
		draw_circle(Vector2(x,75),42,Color.WHITE,true,-1,true)
	var tone := INK if history.size() else Color("c8bec0")
	draw_arc(Vector2(532,78),16,-PI*0.58,PI*0.75,40,tone,5,true)
	draw_polyline(PackedVector2Array([Vector2(538,51),Vector2(526,62),Vector2(538,73)]),tone,5,true)
	draw_polyline(PackedVector2Array([Vector2(620,67),Vector2(623,94),Vector2(647,94),Vector2(650,67)]),INK,4,true)
	for x in [631,639]: draw_line(Vector2(x,72),Vector2(x,87),INK,3,true)
	draw_line(Vector2(615,62),Vector2(655,62),INK,5,true)
	draw_line(Vector2(628,55),Vector2(642,55),INK,5,true)
	box(Rect2(24,tray_y+6,672,216),50,Color("e8d9cd"))
	box(Rect2(24,tray_y,672,216),50,Color("fffdfa"))
	if challenge:
		label(Vector2(247,tray_y+76),"Stir inside the ring" if not won else "Collected! Tap Next",28,INK,421)
	for i in 8:
		if challenge and i not in [LEVELS[level][2],LEVELS[level][3]]: continue
		var pos := swatch(i)
		if selected==i: draw_arc(pos,37,0,TAU,64,INK,4,true)
		draw_circle(pos+Vector2(0,2),32,Color("e3d9d1"),true,-1,true)
		var color := Color(COLORS[i])
		draw_circle(pos,31,color.darkened(0.14),true,-1,true)
		draw_circle(pos-Vector2(0,2),29,color,true,-1,true)
		draw_arc(pos,22,3.65,4.58,20,Color(1,1,1,0.57),5,true)
	draw_line(Vector2(62,tray_y+119),Vector2(658,tray_y+119),Color("eee5dc"),2)
	label(Vector2(60,tray_y+176),"Brush size",30)
	var y:=tray_y+166
	draw_circle(Vector2(249,y),6,INK)
	draw_circle(Vector2(641,y),16,INK,true,-1,true)
	box(Rect2(278,y-6,320,12),6,Color("eadfd8"))
	box(Rect2(278,y-6,320*brush+1,12),6,INK)
	draw_circle(Vector2(278+brush*320,y),23,INK,true,-1,true)
	draw_circle(Vector2(278+brush*320,y),17,Color.WHITE,true,-1,true)

func draw_tip():
	if album: return
	if challenge and not won:
		overlay.draw_arc(center,55,0,TAU,80,Color(0.1,0.08,0.15,0.27),5,true)
		overlay.draw_arc(center,55,0,TAU,80,Color(1,1,1,0.91),3,true)
	if mode=="color":
		overlay.draw_circle(last,45,Color(COLORS[selected]),true,-1,true)
	elif mode=="stir":
		overlay.draw_arc(last,brush_radius()*SIZE,0,TAU,64,Color(1,1,1,0.56),3,true)

func brush_radius():
	return lerpf(0.065,0.21,brush)

func press(p:Vector2):
	last=p
	if p.distance_to(Vector2(431,75))<47:
		muted=not muted
		if muted:
			pop.stop()
			rub.stop()
		save_collection()
	elif Rect2(44,137,632,68).has_point(p):
		var tab:=clampi(int((p.x-44)/210),0,2)
		album=tab==2
		bowl.visible=not album
		if not album and challenge!=(tab==1): switch_mode()
	elif album:
		for i in LEVELS.size():
			if album_tile(i).has_point(p):
				if i in unlocked:
					use_color(i)
				else:
					level=i
					album=false
					bowl.visible=true
					if challenge: start_level()
					else: switch_mode()
				break
	elif p.y>=865 and p.y<1024:
		for i in MEDIA.size():
			if material_tile(i).has_point(p): set_medium(i)
	elif challenge and Rect2(541,208,150,63).has_point(p):
		level=(level+1)%LEVELS.size()
		start_level()
	elif p.distance_to(Vector2(532,75))<48:
		commands.append([4])
		if challenge: commands.append([8,level])
	elif p.distance_to(Vector2(635,75))<48:
		if challenge:
			start_level()
			return
		commands.append([5])
		commands.append([3])
		drops=0
		selected=-1
	elif p.distance_to(center)<SIZE*0.47:
		mode="stir"
		pristine=true
	elif abs(p.y-tray_y-166)<52 and p.x>210:
		mode="size"
		move(p)
	else:
		for i in 8:
			if challenge and i not in [LEVELS[level][2],LEVELS[level][3]]: continue
			if p.distance_to(swatch(i))<41:
				selected=i
				mode="color"
	queue_redraw()
	overlay.queue_redraw()

func move(p:Vector2):
	if mode=="size":
		brush=clampf((p.x-278)/320,0,1)
		queue_redraw()
	elif mode=="stir":
		p=center+(p-center).limit_length(SIZE*0.46)
		var delta:= (p-last)/SIZE
		if delta.length()<0.002: return
		stir_sound(delta.length())
		if pristine:
			commands.append([5])
			pristine=false
		var count:=ceili(delta.length()/(brush_radius()*0.43))
		for i in range(1,count+1):
			commands.append([2,(last-center)/SIZE+Vector2.ONE*0.5+delta*i/count,brush_radius(),delta/count])
	last=p
	overlay.queue_redraw()

func release(p:Vector2):
	if mode=="color":
		var offset:Vector2=(p-center)/SIZE
		if p.distance_to(swatch(selected))<48:
			offset=Vector2.RIGHT.rotated(drops*2.4)*minf(0.22,drops*0.15)
		if offset.length()<0.5:
			commands.append([5])
			commands.append([1,Vector2.ONE*0.5+offset.limit_length(0.32),0.135,selected])
			drop_sound()
			drops+=1
			if challenge and not won: score=0
			queue_redraw()
	elif mode=="stir":
		move(p)
		if challenge and not pristine: commands.append([8,level])
	mode=""
	pointer=-2
	overlay.queue_redraw()

func _input(event):
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		var id:int=event.index if event is InputEventScreenTouch else -1
		if event.pressed and pointer==-2:
			pointer=id
			press(to_local(event.position))
		elif not event.pressed and pointer==id: release(to_local(event.position))
	elif (event is InputEventScreenDrag and event.index==pointer) or (event is InputEventMouseMotion and pointer==-1):
		move(to_local(event.position))

func set_medium(index:int):
	medium=index
	surface.set_shader_parameter("medium",index)
	queue_redraw()

func switch_mode():
	challenge=not challenge
	selected=-1
	commands.append([6,challenge])
	if challenge:
		saved_medium=medium
		saved_drops=drops
		start_level()
	else:
		drops=saved_drops
		set_medium(saved_medium)
	overlay.queue_redraw()

func start_level():
	score=0
	won=false
	drops=0
	selected=-1
	commands.append([7])
	commands.append([3])
	for i in 2:
		commands.append([1,Vector2(0.37+0.26*i,0.5),0.16,LEVELS[level][2+i]])
	queue_redraw()
	overlay.queue_redraw()

func evaluate_mix():
	var pixels := buffers[current].get_texture().get_image()
	var goal: Array=LEVELS[level]
	var target: Vector3=DYES[goal[2]].lerp(DYES[goal[3]],goal[4])
	var span:float=DYES[goal[2]].distance_to(DYES[goal[3]])
	var error:=0.0
	var samples:=0
	# Score each point separately so two unmixed halves cannot pass.
	var radius:=roundi(55.0/SIZE*pixels.get_width())
	for y in range(-radius,radius,5):
		for x in range(-radius,radius,5):
			if x*x+y*y>radius*radius: continue
			var c:=pixels.get_pixelv(pixels.get_size()/2+Vector2i(x,y))
			var diff:=Vector3(c.r,c.g,c.b)-target
			error+=clampf(diff.length()/span,0.0,1.0) if c.a>0.045 else 1.0
			samples+=1
	score=roundi(100.0*(1.0-error/samples))
	won=score>=PASS_SCORE
	if won and level not in unlocked:
		unlocked.append(level)
		save_collection()
		drop_sound(1.45)
	queue_redraw()
	overlay.queue_redraw()

func material_tile(i:int) -> Rect2:
	if i<4:
		return Rect2([25,176,338,536][i],872,[144,155,191,159][i],64)
	return Rect2(25+225*(i-4),945,219,64)

func stir_sound(speed:float):
	if muted: return
	var clip:=dry if medium in [1,6] else wet
	if rub.stream!=clip: rub.stream=clip
	intensity=clampf(speed*35,0.0,1.0)
	rub.pitch_scale=[0.88,1.13,1.22,0.95,1.12,0.68,0.79][medium]+0.13*intensity
	sustain=0.095
	if not rub.playing: rub.play()

func drop_sound(pitch:=1.0):
	if muted: return
	pop.pitch_scale=pitch*randf_range(0.93,1.08)
	pop.play()

func load_collection():
	var file:=ConfigFile.new()
	if file.load(save_path)!=OK: return
	muted=file.get_value("sound","muted",false)
	unlocked.clear()
	for i in LEVELS.size():
		if file.get_value("colors",LEVELS[i][0],false): unlocked.append(i)

func save_collection():
	var file:=ConfigFile.new()
	file.set_value("sound","muted",muted)
	for i in unlocked: file.set_value("colors",LEVELS[i][0],true)
	if file.save(save_path)!=OK: push_warning("Could not save collection")

func album_tile(i:int) -> Rect2:
	return Rect2(38+330*(i%2),352+289*(i/2),314,268)

func draw_album():
	label(Vector2(0,273),"My colors   %d / %d"%[unlocked.size(),LEVELS.size()],44,INK,720)
	label(Vector2(0,318),"Tap a shade to play or add it to free play",27,MUTED,720)
	for i in LEVELS.size():
		var tile:=album_tile(i)
		var at:=tile.position
		var owned:=i in unlocked
		box(tile,38,Color("fffdfa"))
		var pos:=at+Vector2(157,87)
		var chip:=Color(LEVELS[i][1])
		draw_circle(pos,63,chip if owned else chip.lightened(0.67),true,-1,true)
		if owned:
			draw_arc(pos,46,3.53,4.61,30,Color(1,1,1,0.65),10,true)
		else:
			draw_arc(pos+Vector2(0,-5),15,PI,TAU,24,INK,5,true)
			box(Rect2(pos-Vector2(21,6),Vector2(42,33)),6,INK)
		label(at+Vector2(0,192),LEVELS[i][0],34,INK,314)
		label(at+Vector2(0,235),"Add to bowl" if owned else "Play challenge",27,Color("26775b") if owned else MUTED,314)

func use_color(i:int):
	album=false
	if challenge: switch_mode()
	bowl.visible=true
	var recipe:Array=LEVELS[i]
	var dye:Vector3=DYES[recipe[2]].lerp(DYES[recipe[3]],recipe[4])
	var offset:=Vector2.RIGHT.rotated(drops*2.4)*minf(0.22,drops*0.15)
	commands.append([5])
	commands.append([1,Vector2.ONE*0.5+offset,0.135,dye])
	selected=-1
	drops+=1
	drop_sound()
