const int BLOCK_SIZE = 32;
const int BUFFER_WIDTH = 1024;

float brightness(highp vec3 color) {
	highp ivec3 rgb = ivec3(floor(color * 255.0 + 0.5));
	return float((rgb.r * 2126 + rgb.g * 7152 + rgb.b * 722 + 20000) / 40000);
}

ivec2 spiral_point(highp int rank) {
	if (rank == 0) {
		return ivec2(0);
	}
	highp int radius = (int(sqrt(float(rank))) + 1) / 2;
	highp int start = radius * 2 - 1;
	highp int offset = rank - start * start;
	int edge = radius * 2;
	int step = offset % edge;
	switch (offset / edge) {
		case 0: return ivec2(radius, 1 - radius + step);
		case 1: return ivec2(radius - 1 - step, radius);
		case 2: return ivec2(-radius, radius - 1 - step);
		default: return ivec2(1 - radius + step, -radius);
	}
}

highp int spiral_rank(ivec2 point) {
	int radius = max(abs(point.x), abs(point.y));
	if (radius == 0) {
		return 0;
	}
	highp int start = radius * 2 - 1;
	int offset;
	if (point.x == radius && point.y != -radius) {
		offset = radius + point.y - 1;
	} else if (point.y == radius) {
		offset = 3 * radius - point.x - 1;
	} else if (point.x == -radius) {
		offset = 5 * radius - point.y - 1;
	} else {
		offset = 7 * radius + point.x - 1;
	}
	return start * start + offset;
}

float sample_score(highp sampler2D frame, ivec2 size, highp int rank) {
	ivec2 point = (size - 1) / 2 + spiral_point(rank);
	if (any(lessThan(point, ivec2(0))) || any(greaterThanEqual(point, size))) {
		return 0.0;
	}
	return brightness(texelFetch(frame, point, 0).rgb);
}

vec4 pack_score(float value) {
	// Space the digits far enough apart to survive framebuffer dithering.
	return vec4(vec2(floor(value / 16.0), mod(value, 16.0)) / 15.0, 0.0, 1.0);
}

ivec2 buffer_point(highp int index) {
	return ivec2(index % BUFFER_WIDTH, index / BUFFER_WIDTH);
}

float read_score(sampler2D buffer, highp int index) {
	vec2 digits = floor(texelFetch(buffer, buffer_point(index), 0).rg * 15.0 + 0.5);
	return digits.x * 16.0 + digits.y;
}
