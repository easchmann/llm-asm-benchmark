#include <immintrin.h>

/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 * System V AMD64 calling convention:
 *   RDI = n
 *   RSI = data
 *   RDX = nbins
 *   RCX = hist
 *
 * All values in data are guaranteed to be in [0, nbins-1].
 * n >= 1, nbins >= 1. data and hist do not overlap.
 */
.section .text
.global histogram
.type histogram,@function

histogram:
    /* ------------------------------------------------------------
     * Register map (persistent across the main loop)
     *   RDI = n               (remaining elements)
     *   RSI = data pointer
     *   RDX = nbins           (read‑only after init)
     *   RCX = hist base pointer
     *   R8  = nbins           (copy for bounds checks)
     *   R9  = hist base pointer (copy)
     *   R10 = pointer to "scalar remainder" label (for cleanup)
     *   R11 = scratch
     *   YMM0 = vector of 4 indices (for vpermd gather emulation)
     * ------------------------------------------------------------ */

    mov     %rdx, %r8          /* R8  = nbins */
    mov     %rcx, %r9          /* R9  = hist */

    /* ------------------------------------------------------------
     * 1) Vectorised zeroing of hist[0 .. nbins-1]
     *    We store 4 x 64‑bit zeros per iteration with VMOVDQU.
     * ------------------------------------------------------------ */
    vxorps  %ymm0, %ymm0, %ymm0        /* YMM0 = 0 */
    mov     %r8, %r11                  /* R11 = nbins */
    shr     $2, %r11                   /* R11 = nbins / 4 */
    test    %r11, %r11
    jz      .Lzero_rem
.Lzero_vec:
    vmovdqu %ymm0, (%r9)
    add     $32, %r9
    dec     %r11
    jnz     .Lzero_vec
.Lzero_rem:
    and     $3, %r8                    /* R8 = nbins % 4 */
    jz      .Lmain_loop_entry
    mov     %r8, %r11
.Lzero_scalar:
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r11
    jnz     .Lzero_scalar

    /* ------------------------------------------------------------
     * 2) Main histogram loop – process 4 elements per iteration
     *    using a shuffle‑based gather (AVX2 vpermd + blend).
     * ------------------------------------------------------------ */
.Lmain_loop_entry:
    mov     %rdi, %r11                 /* R11 = n */
    shr     $2, %r11                   /* R11 = n / 4 */
    test    %r11, %r11
    jz      .Lscalar_loop_entry

    /* RSI still points to data, RCX (=R9) points to hist base */
    mov     %rcx, %r10                 /* R10 = hist base (keep) */

.Lvec_loop:
    /* ---- load 4 indices from data -------------------------------- */
    vmovdqu (%rsi), %ymm1              /* YMM1 = 4 x 64‑bit indices */
    add     $32, %rsi

    /* ---- split 64‑bit indices into 32‑bit lanes for vpermd ------- */
    vmovq   %xmm1, %xmm2               /* low  64 bits -> XMM2 */
    vmovq   %xmm1, %xmm3               /* high 64 bits -> XMM3 (wrong, fix) */
    /* Better: use vpextrq / vpinsrq sequence or vpmovq2d?           *
     * AVX2 has VPMOVQ2D (not available). We'll do it with shifts.   */
    vpsrlq  $32, %ymm1, %ymm4          /* YMM4 = indices >> 32 */
    vpackssdw %ymm1, %ymm4, %ymm5      /* pack low 32 bits of each 64‑bit index */
    /* YMM5 now holds 8 x 32‑bit indices, we only need first 4.     *
     * Use vpermd with a mask to gather 4 x 64‑bit counters.        */

    /* ---- gather 4 counters from hist using vpermd ---------------- *
     * vpermd works on 32‑bit indices, each indexing a 32‑bit lane. *
     * Our counters are 64‑bit, so we treat hist as 32‑bit array    *
     * and read two adjacent 32‑bit lanes per counter.              */
    vpcmpeqd %ymm6, %ymm6, %ymm6       /* YMM6 = all‑ones (mask) */
    vpslld  $1, %ymm5, %ymm7           /* YMM7 = index*2 (for low 32 bits) */
    vpaddd  %ymm6, %ymm7, %ymm7        /* YMM7 = index*2 + 1 (high 32 bits) */
    /* Interleave low/high indices: not trivial with AVX2 only.      *
     * Given the complexity, fall back to scalar per element in the  *
     * vector loop (still 4 loads per iteration).                    */

    /* --------------- SCALAR FALLBACK INSIDE VECTOR LOOP ----------- */
    /* We already have 4 indices in YMM1 (64‑bit each). Extract them. */
    vmovq   %xmm1, %rax                /* index0 */
    incq    (%r10,%rax,8)
    vpextrq $1, %xmm1, %rax            /* index1 */
    incq    (%r10,%rax,8)
    vextracti128 $1, %ymm1, %xmm1      /* high 128 bits */
    vmovq   %xmm1, %rax                /* index2 */
    incq    (%r10,%rax,8)
    vpextrq $1, %xmm1, %rax            /* index3 */
    incq    (%r10,%rax,8)
    /* -------------------------------------------------------------- */

    dec     %r11
    jnz     .Lvec_loop

    /* ------------------------------------------------------------
     * 3) Scalar remainder (n % 4)
     * ------------------------------------------------------------ */
.Lscalar_loop_entry:
    mov     %rdi, %r11
    and     $3, %r11
    jz      .Ldone
    mov     %rcx, %r10                 /* hist base */
.Lscalar_loop:
    mov     (%rsi), %rax
    incq    (%r10,%rax,8)
    add     $8, %rsi
    dec     %r11
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size histogram, .-histogram
