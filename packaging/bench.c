/* OpenCL speed on the accelerator: best of 5 after a warm-up, timed with the host clock around clFinish */
#define CL_TARGET_OPENCL_VERSION 120
#define CL_USE_DEPRECATED_OPENCL_1_2_APIS
#include <CL/cl.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#define CK(e) do { cl_int r_ = (e); if (r_) { printf("line %d: error %d\n", __LINE__, r_); exit(1); } } while (0)
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
static cl_command_queue q;
static double best(cl_kernel k, size_t g) { double b = 1e9; for (int i = 0; i < 6; ++i) { double t = now(); CK(clEnqueueNDRangeKernel(q, k, 1, 0, &g, 0, 0, 0, 0)); CK(clFinish(q)); t = now() - t; if (i && t < b) b = t; } return b; }
int main(void)
{
    cl_platform_id p[8]; cl_uint np; cl_device_id d = 0; cl_int e; CK(clGetPlatformIDs(8, p, &np));
    for (cl_uint i = 0; i < np && !d; ++i) if (clGetDeviceIDs(p[i], CL_DEVICE_TYPE_ACCELERATOR, 1, &d, 0)) d = 0;
    if (!d) return puts("no accelerator"), 1;
    char s[200]; cl_uint cu; cl_ulong mem; clGetDeviceInfo(d, CL_DEVICE_NAME, 200, s, 0); clGetDeviceInfo(d, CL_DEVICE_MAX_COMPUTE_UNITS, 4, &cu, 0); clGetDeviceInfo(d, CL_DEVICE_GLOBAL_MEM_SIZE, 8, &mem, 0);
    printf("%s, %u compute units, %lu MB\n", s, cu, (unsigned long)(mem >> 20));
    cl_context x = clCreateContext(0, 1, &d, 0, 0, &e); CK(e); q = clCreateCommandQueue(x, d, 0, &e); CK(e);
    static char src[65536]; FILE *f = fopen("bench.cl", "r"); src[fread(src, 1, 65535, f)] = 0; const char *sp = src;
    cl_program g = clCreateProgramWithSource(x, 1, &sp, 0, &e); CK(e); double t = now(); CK(clBuildProgram(g, 1, &d, "-cl-fast-relaxed-math -cl-mad-enable -DITER=4096", 0, 0)); printf("build %.2f s\n", now() - t);
    size_t n = 32u << 20; cl_mem b[3]; for (int i = 0; i < 3; ++i) { b[i] = clCreateBuffer(x, 0, n * 4, 0, &e); CK(e); }
    float *h = aligned_alloc(4096, n * 4); for (size_t i = 0; i < n; ++i) h[i] = (i * 7919 % 1000) * 0.001f;
    double w = 1e9, r = 1e9; for (int i = 0; i < 5; ++i) { t = now(); CK(clEnqueueWriteBuffer(q, b[1], 1, 0, n * 4, h, 0, 0, 0)); t = now() - t; if (t < w) w = t; t = now(); CK(clEnqueueReadBuffer(q, b[1], 1, 0, n * 4, h, 0, 0, 0)); t = now() - t; if (t < r) r = t; }
    printf("PCIe: write %.2f GB/s, read %.2f GB/s\n", n * 4e-9 / w, n * 4e-9 / r); CK(clEnqueueWriteBuffer(q, b[2], 1, 0, n * 4, h, 0, 0, 0));
    float a = 0.999f, c = 0.001f; size_t m = 1 << 20; cl_kernel k = clCreateKernel(g, "fma16", &e); CK(e);
    clSetKernelArg(k, 0, sizeof *b, &b[0]); clSetKernelArg(k, 1, 4, &a); clSetKernelArg(k, 2, 4, &c); t = best(k, m); printf("fma: %.0f GFLOP/s\n", m * 4096.0 * 8 / t * 1e-9);
    k = clCreateKernel(g, "triad", &e); CK(e); for (int i = 0; i < 3; ++i) clSetKernelArg(k, i, sizeof *b, &b[i]); clSetKernelArg(k, 3, 4, &a); t = best(k, n); printf("triad: %.0f GB/s\n", n * 12e-9 / t);
    cl_uint N = 65536; k = clCreateKernel(g, "nbody", &e); CK(e); clSetKernelArg(k, 0, sizeof *b, &b[1]); clSetKernelArg(k, 1, sizeof *b, &b[0]); clSetKernelArg(k, 2, 4, &N); t = best(k, N); printf("n-body %u: %.0f GFLOP/s (20 per pair)\n", N, 20.0 * N * N / t * 1e-9);
    return 0;
}
