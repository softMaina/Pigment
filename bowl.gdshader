shader_type canvas_item;
render_mode unshaded;
uniform int medium;
uniform sampler2D film : filter_linear, repeat_disable;

vec3 ryb(vec3 k){
	// Split pigment into neutral, primary and paired components.
	float sum = dot(k,vec3(1.0));
	float black = clamp((sum-1.0)*0.5,0.0,1.0);
	vec3 v = max(k-black,vec3(0.0));
	float neutral = min(v.x,min(v.y,v.z));
	v -= neutral;
	vec3 pairs = min(v,v.yzx);
	v -= pairs+pairs.zxy;
	vec3 color = max(0.0,1.0-sum)*vec3(1.0,0.989,0.958)
		+ black*vec3(0.105,0.083,0.15) + neutral*3.0*vec3(0.43,0.30,0.25)
		+ v.x*vec3(0.98,0.185,0.235) + v.y*vec3(1.0,0.835,0.035) + v.z*vec3(0.055,0.435,0.985)
		+ 2.0*(pairs.x*vec3(1.0,0.405,0.035)+pairs.y*vec3(0.02,0.72,0.342)+pairs.z*vec3(0.53,0.235,0.86));
	return color;
}
float depth(vec2 uv){return texture(film,uv).a;}
void fragment(){
	vec2 p = UV-0.5;
	float r = length(p);
	float light = dot(p,vec2(-1.0,-1.35));
	float edge = smoothstep(0.308,0.463,r);
	vec3 china = vec3(0.977,0.966,0.948)-edge*(0.081+0.115*light)*vec3(0.84,0.97,1.0);
	china += 0.07*exp(-pow(abs(r-0.442)*98.0,2.0));
	china = mix(china,vec3(0.986,0.978,0.96)+light*0.059-0.144*smoothstep(0.484,0.5,r),smoothstep(0.457,0.47,r));
	china += 0.045*exp(-pow(abs(r-0.474)*150.0,2.0));
	vec4 f = texture(film,UV);
	vec2 dx = vec2(0.003,0.0);
	vec2 dy = dx.yx;
	vec2 q = UV-vec2(0.006,0.012);
	float shadow = (depth(q)+depth(q+dx)+depth(q-dx)+depth(q+dy)+depth(q-dy))*0.2;
	china *= 1.0-0.22*smoothstep(0.0,0.55,shadow);
	vec2 grad = vec2(depth(UV+dx)-depth(UV-dx),depth(UV+dy)-depth(UV-dy));
	vec3 n=normalize(vec3(-grad*(medium==2 ? 1.4 : 9.0),1.0));
	vec3 L=normalize(vec3(-0.55,-0.68,0.82));
	vec3 H=normalize(L+vec3(0,0,1));
	float spec=max(dot(n,H),0.0);
	vec3 paint=ryb(f.rgb)*(0.77+0.32*dot(n,L));
	paint += 0.13*pow(spec,16.0)+0.58*pow(spec,105.0);
	paint += 0.26*pow(max(dot(n,normalize(vec3(0.36,-0.32,1))),0.0),145.0);
	if(medium==4){
		vec2 cell=UV*71.0;
		vec2 id=floor(cell);
		float seed=fract(sin(dot(id,vec2(41.1,73.7)))*4375.0);
		vec2 a=abs(fract(cell)-0.24-0.52*fract(vec2(seed*17.0,seed*3.0)));
		float pulse=pow(0.5+0.5*sin(TIME*3.2+seed*63.0),5.0);
		float star=exp(-min(a.x,a.y)*30.0-max(a.x,a.y)*4.0);
		paint+=vec3(1.0,0.88+0.12*seed,0.65+0.35*seed)*(1.0-smoothstep(0.04,0.15,length(a))+2.4*pulse*star);
	}else if(medium==5){
		paint=mix(china,paint,0.52+0.46*f.a)+vec3(0.2,0.25,0.22)*pow(1.0-n.z,2.0)+0.6*pow(spec,58.0);
	}else if(medium==1 || medium==6){
		vec3 seed=fract(floor(UV.xyx*575.0)*0.1031);
		seed+=dot(seed,seed.yzx+33.33);
		float dust=fract((seed.x+seed.y)*seed.z);
		paint=mix(ryb(f.rgb),vec3(1.0),0.13)*(0.76+0.18*dot(n,L)+0.34*(dust-0.5));
		if(medium==6){
			paint=mix(ryb(f.rgb),vec3(0.98,0.81,0.53),0.21)*(0.76+0.32*dot(n,L)+0.42*(dust-0.5));
		}
	}else if(medium==2){
		paint=mix(china,ryb(f.rgb),0.28+0.61*smoothstep(0.02,0.65,f.a));
	}else if(medium==3){
		float band=0.5+0.5*cos(17.0*n.y+7.0*n.x+11.0*p.y);
		paint=paint*(0.58+0.57*band)+0.38*pow(band,5.0);
	}
	COLOR=vec4(mix(china,paint,smoothstep(0.005,0.069,f.a)),1.0-smoothstep(0.498,0.5,r));
}
