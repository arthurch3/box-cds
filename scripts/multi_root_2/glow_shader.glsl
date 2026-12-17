// root_generator / glow_shader : combine image nette + glow serre + halo large
uniform vec4 uGlow;  // x = intensite glow, y = intensite halo, z = gamma/expo, w = saturation
out vec4 fragColor;
void main()
{
	vec2 uv = vUV.st;
	vec3 a = texture(sTD2DInputs[0], uv).rgb;
	vec3 b = texture(sTD2DInputs[1], uv).rgb;
	vec3 c = texture(sTD2DInputs[2], uv).rgb;
	vec3 col = a + b * uGlow.x + c * uGlow.y;
	col *= uGlow.z;
	col = col / (1.0 + max(col - 1.0, 0.0)); // compression douce des hautes lumieres
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l), col, uGlow.w);
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
