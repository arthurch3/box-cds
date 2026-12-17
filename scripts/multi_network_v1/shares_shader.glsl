// multi_network_v1 / shares_shader : un canal par reseau (1 si le pixel lui appartient)
// moyenne ensuite par analyze -> part de territoire de chaque reseau (mode "mange la couleur")
out vec4 fragColor;
void main()
{
	vec4 st = texelFetch(sTD2DInputs[0], ivec2(gl_FragCoord.xy), 0);
	int o = int(st.r + 0.5);
	fragColor = vec4(o == 1, o == 2, o == 3, o == 4);
}
