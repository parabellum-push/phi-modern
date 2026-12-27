__kernel void nbody(__global const float4 *pos, __global float4 *acc, const uint n, const float eps)
{
    const size_t i = get_global_id(0);
    const float4 p = pos[i];
    float4 a = (float4)(0.0f, 0.0f, 0.0f, 0.0f);
    for (uint j = 0; j < n; ++j) {
        float4 d = pos[j] - p;
        d.w = 0.0f;
        const float r2 = dot(d, d) + eps;
        const float s = pos[j].w / (r2 * sqrt(r2));
        a += d * s;
    }
    acc[i] = a;
}
__kernel void saxpy(__global const float *x, __global float *y, const float a)
{
    const size_t i = get_global_id(0);
    y[i] = a * x[i] + y[i];
}
__kernel void groupsum(__global const float *x, __global float *out, __local float *tmp)
{
    const size_t l = get_local_id(0), n = get_local_size(0);
    tmp[l] = x[get_global_id(0)];
    barrier(CLK_LOCAL_MEM_FENCE);
    if (l == 0) {
        float s = 0.0f;
        for (size_t k = 0; k < n; ++k) s += tmp[k];
        out[get_group_id(0)] = s;
    }
}
