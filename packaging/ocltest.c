/* small OpenCL check: runs saxpy, groupsum and nbody from vadd.cl and compares with plain C */
#define CL_TARGET_OPENCL_VERSION 120
#define CL_USE_DEPRECATED_OPENCL_1_2_APIS
#include <CL/cl.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#define CK(e) do { cl_int r_ = (e); if (r_) { printf("line %d: error %d\n", __LINE__, r_); return 1; } } while (0)
int main(int c, char **v)
{
    cl_platform_id pl[8]; cl_uint np; cl_int e; char s[256];
    cl_device_type want = c > 2 && v[2][0] == 'a' ? CL_DEVICE_TYPE_ACCELERATOR : CL_DEVICE_TYPE_ALL;
    CK(clGetPlatformIDs(8, pl, &np)); cl_device_id d = 0;
    for (cl_uint i = 0; i < np && !d; ++i) { clGetPlatformInfo(pl[i], CL_PLATFORM_NAME, 256, s, 0); printf("platform %s\n", s); if (clGetDeviceIDs(pl[i], want, 1, &d, 0)) d = 0; }
    if (!d) { puts("no device"); return 1; }
    clGetDeviceInfo(d, CL_DEVICE_NAME, 256, s, 0); printf("device %s\n", s);
    cl_context x = clCreateContext(0, 1, &d, 0, 0, &e); CK(e);
    cl_command_queue q = clCreateCommandQueue(x, d, 0, &e); CK(e);
    FILE *f = fopen(v[1], "r"); static char src[65536]; src[fread(src, 1, 65535, f)] = 0; const char *p = src;
    cl_program g = clCreateProgramWithSource(x, 1, &p, 0, &e); CK(e);
    e = clBuildProgram(g, 1, &d, "-cl-fast-relaxed-math", 0, 0);
    if (e) { static char log[1<<24]; clGetProgramBuildInfo(g, d, CL_PROGRAM_BUILD_LOG, 1<<24, log, 0); printf("build %d\n%s\n", e, log); return 1; }
    enum { N = 1024, L = 16 }; static float a[N], b[N], o[N], w[N/L]; float k = 2.5f; int bad = 0;
    for (int i = 0; i < N; ++i) { a[i] = i % 97 * 0.25f; b[i] = i % 31; }
    cl_mem A = clCreateBuffer(x, CL_MEM_COPY_HOST_PTR, sizeof a, a, &e); CK(e); cl_mem B = clCreateBuffer(x, CL_MEM_COPY_HOST_PTR, sizeof b, b, &e); CK(e);
    size_t gs = N, ls = L; cl_kernel K = clCreateKernel(g, "saxpy", &e); CK(e);
    clSetKernelArg(K, 0, sizeof A, &A); clSetKernelArg(K, 1, sizeof B, &B); clSetKernelArg(K, 2, 4, &k);
    CK(clEnqueueNDRangeKernel(q, K, 1, 0, &gs, &ls, 0, 0, 0)); CK(clEnqueueReadBuffer(q, B, 1, 0, sizeof o, o, 0, 0, 0));
    for (int i = 0; i < N; ++i) bad += fabsf(o[i] - (k * a[i] + b[i])) > 1e-3f; printf("saxpy: %d wrong\n", bad); int t = bad; bad = 0;
    K = clCreateKernel(g, "groupsum", &e); CK(e); clSetKernelArg(K, 0, sizeof A, &A); clSetKernelArg(K, 1, sizeof B, &B); clSetKernelArg(K, 2, 4 * L, 0);
    CK(clEnqueueNDRangeKernel(q, K, 1, 0, &gs, &ls, 0, 0, 0)); CK(clEnqueueReadBuffer(q, B, 1, 0, sizeof w, w, 0, 0, 0));
    for (int i = 0; i < N/L; ++i) { float r = 0; for (int j = 0; j < L; ++j) r += a[i*L+j]; bad += fabsf(r - w[i]) > 1e-2f; } printf("groupsum (barrier): %d wrong\n", bad); t += bad; bad = 0;
    K = clCreateKernel(g, "nbody", &e); CK(e); cl_uint n = N/4; float eps = 0.01f; gs = n;
    clSetKernelArg(K, 0, sizeof A, &A); clSetKernelArg(K, 1, sizeof B, &B); clSetKernelArg(K, 2, 4, &n); clSetKernelArg(K, 3, 4, &eps);
    CK(clEnqueueNDRangeKernel(q, K, 1, 0, &gs, &ls, 0, 0, 0)); CK(clEnqueueReadBuffer(q, B, 1, 0, sizeof o, o, 0, 0, 0));
    for (cl_uint i = 0; i < n; ++i) { float r = 0; for (cl_uint j = 0; j < n; ++j) { float dx = a[4*j]-a[4*i], dy = a[4*j+1]-a[4*i+1], dz = a[4*j+2]-a[4*i+2], r2 = dx*dx+dy*dy+dz*dz+eps; r += dx*a[4*j+3]/(r2*sqrtf(r2)); } bad += fabsf(r - o[4*i]) > 1e-2f * (1 + fabsf(r)); }
    printf("nbody (float4): %d wrong\n", bad); return t + bad != 0;
}
