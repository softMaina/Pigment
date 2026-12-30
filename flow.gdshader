shader_type canvas_item;
render_mode unshaded, blend_disabled;

// RGB stores pigment coordinates. Alpha stores film thickness.
uniform sampler2D previous : filter_linear, repeat_disable;
uniform int action;
uniform int medium;

float grain(vec2 p){
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
uniform vec2 tip;
uniform vec4 path[8];
uniform int steps;
uniform vec3 pigment;
uniform float radius;

vec4 deposit(vec4 old, vec2 p, vec3 color, float angle){
	p += vec2(0.035*sin(p.y*5.0+angle),0.045*sin(p.x*4.0-angle));
	float r = length(p);
	float a = atan(p.y,p.x+0.00001)+angle;
	r *= 1.0+0.04*cos(3.0*a)+0.024*sin(5.0*a);
	float swirl = 2.0*a + 14.0*r;
	float h = sqrt(max(0.0,1.0-r*r))*(0.67+0.095*sin(swirl)*smoothstep(0.0,0.33,r)
		+0.024*sin(2.0*swirl)+0.009*cos(5.0*swirl));
	h += 0.17*exp(-22.0*r*r);
	if(medium==5){
		h=0.87*sqrt(max(0.0,1.0-r*r))+0.04*sin(swirl)*(1.0-smoothstep(0.4,1.0,r));
	}else if(medium==6){
		h=(1.0-smoothstep(0.76,1.05,r+0.07*grain(floor(p*56.0))))*(0.68+0.17*grain(floor(p*44.0)));
	}else if(medium==1){
		float dust=grain(floor(p*85.0));
		h=max(0.0,1.0-r*0.91+0.38*(dust-0.5))*(0.64+0.34*dust);
		if(r>0.84 && r<1.42 && dust>0.92+0.13*(r-0.84)){h+=0.18;}
	}else if(medium==2){
		h=0.4*(1.0-smoothstep(0.85,1.14,r))+0.16*exp(-abs(r-1.0)*38.0);
	}
	float coverage = medium==1 ? smoothstep(0.0,0.11,h) : smoothstep(0.0,0.34,h);
	return vec4(mix(old.rgb,color,coverage), min(1.0,old.a+h*(1.0-old.a*0.76)));
}

void fragment(){
	vec2 p = UV-0.5;
	vec4 c = texture(previous,UV);
	if(action==0){
		c = vec4(0.0);
		c = deposit(c,(p+vec2(0.035,0.157))/0.157,vec3(0,1,0),1.5);
		c = deposit(c,(p-vec2(-0.141,0.119))/0.153,vec3(1,0,0),3.1);
		c = deposit(c,(p-vec2(0.143,0.075))/0.158,vec3(0,0,1),0.2);
	}else if(action==1){
		c = deposit(c,(UV-tip)/radius,pigment,tip.x*18.0);
	}else if(action==2){
		vec2 src = UV;
		vec2 offset = vec2(0.0);
		float weight = 0.0;
		float relief = 1.0;
		float furrow = 0.0;
		float dust = grain(floor(UV*640.0));
		float drag = medium==1 ? 0.42+0.5*dust : (medium==2 ? 1.04 : 0.94);
		// Trace back through coalesced pointer events, newest first.
		for(int i=steps-1; i>=0; i--){
			vec2 d = (src-path[i].xy)/radius;
			vec2 motion = path[i].zw;
			float r = length(d);
			float w = 1.0-smoothstep(0.12,1.0,r);
			if(w>0.0 || (medium==5 && r<1.42)){
				vec2 dir = normalize(motion+0.0000001);
				vec2 side = vec2(-dir.y,dir.x);
				float speed = min(length(motion)/radius,0.55);
				float across=dot(d,side);
				if(medium==5){
					w=1.0-smoothstep(0.36,1.42,r);
					drag=1.22;
				}else if(medium==6){
					w=1.0-smoothstep(0.54,0.95,r+0.12*(dust-0.5));
					drag=0.66;
				}
				float strand=sin(24.0*across+1.4*sin(5.0*r));
				float rim=exp(-abs(abs(across)-0.64)*14.0);
				src -= w*(motion*(drag+0.032*strand)+side*across*speed*radius*0.38);
				if(w>weight){offset = side*radius*(medium==2 ? 0.17 : 0.061)*w;}
				weight=max(w,weight);
				// Build banks beside the tool and comb fine grooves into the wake.
				float strength=clamp(speed*5.0,0.0,1.0);
				furrow += strength*(0.115*rim*smoothstep(0.0,0.32,w)+0.031*strand*w-0.021*w);
				relief *= 1.0+speed*w*(0.08*strand-0.035);
			}
		}
		if(weight>0.0){
			vec4 b = texture(previous,src);
			vec4 l = texture(previous,src-offset);
			vec4 h = texture(previous,src+offset);
			vec4 blend=vec4(1.0,0.14,0.14,0.21);
			if(medium==1){blend=vec4(1.0,0.08,0.08,0.42);}
			if(medium==2){blend=vec4(1.0,0.62,0.62,0.58);}
			if(medium==5){blend=vec4(1.0,0.05,0.05,0.09);}
			if(medium==6){blend=vec4(1.0,0.03,0.03,0.58);}
			vec4 weights = vec4(b.a,l.a,h.a,c.a)*blend;
			float total = dot(weights,vec4(1.0));
			c.rgb = (b.rgb*weights.x+l.rgb*weights.y+h.rgb*weights.z+c.rgb*weights.w)/max(total,0.0001);
			float depth = total/dot(blend,vec4(1.0));
			float body = mix(depth,max(depth,c.a*0.86),weight);
			if(medium==5){
				c.a=mix(depth,max(depth,c.a*0.92),weight)+0.17*weight*(body-depth);
			}else if(medium==6){
				c.a=body*(1.0+0.12*weight*(dust-0.5))+clamp(furrow*1.8,-0.14,0.17)*smoothstep(0.0,0.25,body);
			}else if(medium==2){
				c.a=depth;
			}else if(medium==1){
				c.a=body*(1.0+weight*0.24*(dust-0.5))+body*furrow;
			}else{
				float raised=body*relief+clamp(furrow,-0.1,0.2)*smoothstep(0.0,0.28,body);
				c.a=mix(raised,0.56,weight*0.12*smoothstep(0.0,0.25,body));
			}
		}
	}else if(action==3){
		c=vec4(0.0);
	}
	COLOR = length(p)<0.46 ? c : vec4(0.0);
}
