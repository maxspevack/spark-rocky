// bigalloc2.cu — the >=4 GiB GPU-allocation probe (spark-rocky #68, #65; NVIDIA/open-gpu-kernel-modules#1269).
// Touches the allocation in 1-GiB slices with a sync per slice, so a fault reports its OFFSET —
// "cudaMalloc succeeds, write faults at offset N GiB" is the reproducible signature for the report.
// Modes:
//   single  <totalGiB>            one cudaMalloc, slice-touched
//   chunked <totalGiB> [chunkGiB] N separate cudaMallocs (default 4 GiB), all touched — discriminates
//                                 per-allocation-size vs total-mapped fault models
//   managed <totalGiB>            cudaMallocManaged, slice-touched (UVM path)
// Output grammar (machine-parseable):
//   BIGALLOC2-PASS | BIGALLOC2-FAULT ... offset_gib=N err=... | BIGALLOC2-ALLOCFAIL ...
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cuda_runtime.h>
__global__ void wr(unsigned char *p, size_t n) {
  size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x, s = (size_t)gridDim.x * blockDim.x;
  for (; i < n; i += s) p[i] = 0x5a;
}
__global__ void wr1(unsigned char *p) { *p = 0x5a; }
__global__ void rd1(unsigned char *p, unsigned char *out) { *out = *p; }
static const size_t GIB = 1ULL << 30;
static long touch_sliced(unsigned char *p, size_t n, cudaError_t *err) {
  size_t slices = (n + GIB - 1) / GIB;
  for (size_t s = 0; s < slices; s++) {
    size_t off = s * GIB, len = (off + GIB <= n) ? GIB : (n - off);
    wr<<<4096, 256>>>(p + off, len);
    cudaError_t e = cudaGetLastError();
    if (e == cudaSuccess) e = cudaDeviceSynchronize();
    if (e != cudaSuccess) { *err = e; return (long)s; }
  }
  *err = cudaSuccess;
  return -1;
}
int main(int argc, char **argv) {
  if (argc < 3) { fprintf(stderr, "usage: %s single|chunked|managed <totalGiB> [chunkGiB=4]\n", argv[0]); return 1; }
  const char *mode = argv[1];
  size_t total = strtoull(argv[2], 0, 10) * GIB;
  size_t chunk = (argc > 3 ? strtoull(argv[3], 0, 10) : 4) * GIB;
  size_t freeB = 0, totB = 0;
  cudaMemGetInfo(&freeB, &totB);
  printf("meminfo free=%.1fGiB total=%.1fGiB request=%zuGiB mode=%s\n",
         freeB / 1073741824.0, totB / 1073741824.0, total / GIB, mode);
  fflush(stdout);
  cudaError_t err = cudaSuccess;
  if (!strcmp(mode, "single") || !strcmp(mode, "managed")) {
    unsigned char *p = 0;
    cudaError_t a = !strcmp(mode, "single") ? cudaMalloc(&p, total) : cudaMallocManaged(&p, total);
    if (a != cudaSuccess) { printf("BIGALLOC2-ALLOCFAIL mode=%s total_gib=%zu err=%s\n", mode, total / GIB, cudaGetErrorString(a)); return 4; }
    printf("alloc %zu GiB OK at base=%p, touching...\n", total / GIB, (void *)p);
    fflush(stdout);
    long f = touch_sliced(p, total, &err);
    if (f >= 0) { printf("BIGALLOC2-FAULT mode=%s total_gib=%zu base=%p offset_gib=%ld err=%s\n", mode, total / GIB, (void *)p, f, cudaGetErrorString(err)); return 3; }
    cudaFree(p);
    printf("BIGALLOC2-PASS mode=%s total_gib=%zu\n", mode, total / GIB);
    return 0;
  }
  if (!strcmp(mode, "chunked")) {
    size_t nch = (total + chunk - 1) / chunk;
    unsigned char **ps = (unsigned char **)calloc(nch, sizeof(void *));
    for (size_t c = 0; c < nch; c++) {
      size_t len = (c + 1 < nch || total % chunk == 0) ? chunk : total % chunk;
      cudaError_t a = cudaMalloc(&ps[c], len);
      if (a != cudaSuccess) { printf("BIGALLOC2-ALLOCFAIL mode=chunked at_chunk=%zu mapped_gib=%zu err=%s\n", c, c * (chunk / GIB), cudaGetErrorString(a)); return 4; }
      long f = touch_sliced(ps[c], len, &err);
      if (f >= 0) { printf("BIGALLOC2-FAULT mode=chunked total_gib=%zu chunk_gib=%zu base=%p cumulative_offset_gib=%zu err=%s\n", total / GIB, chunk / GIB, (void *)ps[c], c * (chunk / GIB) + (size_t)f, cudaGetErrorString(err)); return 3; }
      if ((c + 1) % 8 == 0 || c + 1 == nch) { printf("  chunk %zu/%zu ok (%zu GiB cumulative)\n", c + 1, nch, (c + 1) * (chunk / GIB)); fflush(stdout); }
    }
    printf("BIGALLOC2-PASS mode=chunked total_gib=%zu chunk_gib=%zu\n", total / GIB, chunk / GIB);
    return 0;
  }
  if (!strcmp(mode, "poke") || !strcmp(mode, "pokeread") || !strcmp(mode, "pokeshift")) {
    // poke <totalGiB> <offsetHex>       write ONE byte at offset. Page-precise probe.
    // pokeread                          read instead of write (fault-type axis).
    // pokeshift <totalGiB> <offsetHex> <guardGiB>  cudaMalloc a guard first to shift the base VA
    //                                  (allocation-relative vs VA-absolute axis).
    size_t off = strtoull(argc > 3 ? argv[3] : "0", 0, 16);
    if (!strcmp(mode, "pokeshift")) {
      size_t guard = (argc > 4 ? strtoull(argv[4], 0, 10) : 1) * GIB;
      unsigned char *g = 0;
      cudaError_t ga = cudaMalloc(&g, guard);
      if (ga != cudaSuccess) { printf("BIGALLOC2-ALLOCFAIL mode=pokeshift guard err=%s\n", cudaGetErrorString(ga)); return 4; }
      printf("guard %zu GiB at base=%p\n", guard / GIB, (void *)g);
    }
    unsigned char *p = 0;
    cudaError_t a = cudaMalloc(&p, total);
    if (a != cudaSuccess) { printf("BIGALLOC2-ALLOCFAIL mode=poke total_gib=%zu err=%s\n", total / GIB, cudaGetErrorString(a)); return 4; }
    printf("alloc %zu GiB OK at base=%p, %s offset 0x%zx...\n", total / GIB, (void *)p, !strcmp(mode, "pokeread") ? "READING" : "poking", off);
    fflush(stdout);
    if (!strcmp(mode, "pokeread")) {
      unsigned char *out = 0;
      cudaMalloc(&out, 64);
      rd1<<<1, 1>>>(p + off, out);
    } else {
      wr1<<<1, 1>>>(p + off);
    }
    cudaError_t e = cudaGetLastError();
    if (e == cudaSuccess) e = cudaDeviceSynchronize();
    if (e != cudaSuccess) { printf("BIGALLOC2-FAULT mode=%s total_gib=%zu base=%p offset=0x%zx err=%s\n", mode, total / GIB, (void *)p, off, cudaGetErrorString(e)); return 3; }
    cudaFree(p);
    printf("BIGALLOC2-PASS mode=%s total_gib=%zu offset=0x%zx\n", mode, total / GIB, off);
    return 0;
  }
  fprintf(stderr, "unknown mode %s\n", mode);
  return 1;
}
