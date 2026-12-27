__kernel void fma16(__global float *o, const float a, const float b)
{ float x = get_global_id(0) * 1e-6f, y = x + 1.0f; for (int i = 0; i < ITER; ++i) { x = mad(x, a, b); y = mad(y, a, b); x = mad(x, a, b); y = mad(y, a, b); } o[get_global_id(0)] = x + y; }
__kernel void triad(__global float *a, __global const float *b, __global const float *c, const float s)
{ const size_t i = get_global_id(0); a[i] = b[i] + s * c[i]; }
__kernel void nbody(__global const float4 *p, __global float4 *acc, const uint n)
{ const float4 q = p[get_global_id(0)]; float ax = 0, ay = 0, az = 0;
  for (uint j = 0; j < n; ++j) { float dx = p[j].x - q.x, dy = p[j].y - q.y, dz = p[j].z - q.z; float r = rsqrt(dx*dx + dy*dy + dz*dz + 1e-3f), s = p[j].w * r * r * r; ax += dx*s; ay += dy*s; az += dz*s; }
  acc[get_global_id(0)] = (float4)(ax, ay, az, 0); }
