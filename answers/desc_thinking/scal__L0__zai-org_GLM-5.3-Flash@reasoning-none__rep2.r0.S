/*
 * scal.S
 *
 *   void scal(long n, double a, double *x)
 *
 *   Computes, in place:  x[i] = a * x[i]  for i = 0 .. n-1
 *
 * System V AMD64 calling convention:
 *   n -> %rdi      (64-bit count)
 *   a -> %xmm0     (scalar double)
 *   x -> %rdx      (pointer to n doubles, unaligned OK)
 *
 * Strategy:
 *   - Broadcast the multiplier into ymm1 = {a,a,a,a}.
 *   - Split n into 4-element AVX blocks and a 0..3 element tail.
 *   - Main loop unrolled 4x (16 doubles per iteration),
 *     leftover blocks handled one block at a time,
 *     remaining 1..3 elements handled with scalar SSE ops.
 *
 * Uses only SSE2/AVX/AVX2 (no AVX-512). No calls, no callee-saved regs touched.
 */

    .text
    .p2align 4
    .globl  scal
    .type   scal, @function

scal:
    /* Defensive guard: n <= 0 -> nothing to do (spec guarantees n >= 1). */
    testq   %rdi, %rdi
    jle     .Ldone

    /* ymm1 = {a, a, a, a};  %xmm0 still holds the scalar for the tail loop. */
    vbroadcastsd    %xmm0, %ymm1

    /* Split n:  rcx = n/4 blocks,  rdi = n % 4 scalar tail elements. */
    movq    %rdi, %rcx
    andq    $3, %rdi
    shrq    $2, %rcx

    testq   %rcx, %rcx
    je      .Ltail

    /* rax = number of 4-block groups, rcx = leftover whole blocks (0..3). */
    movq    %rcx, %rax
    shrq    $2, %rax
    andq    $3, %rcx

    testq   %rax, %rax
    je      .Lblocks

.Lvec16:                                /* ---- 16 doubles per iteration ---- */
    vmulpd     0(%rdx), %ymm1, %ymm2
    vmulpd    32(%rdx), %ymm1, %ymm3
    vmulpd    64(%rdx), %ymm1, %ymm4
    vmulpd    96(%rdx), %ymm1, %ymm5
    vmovupd   %ymm2,    0(%rdx)
    vmovupd   %ymm3,   32(%rdx)
    vmovupd   %ymm4,   64(%rdx)
    vmovupd   %ymm5,   96(%rdx)
    addq      $128, %rdx
    subq      $1, %rax
    jne       .Lvec16

.Lblocks:                               /* ---- leftover whole blocks (0..3) ---- */
    testq   %rcx, %rcx
    je      .Ltail
.Lvec4:                                 /* 4 doubles per iteration */
    vmulpd  (%rdx), %ymm1, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    subq    $1, %rcx
    jne     .Lvec4

.Ltail:                                 /* ---- remaining 0..3 elements ---- */
    testq   %rdi, %rdi
    je      .Ldone
.Lscalar:
    vmovsd  (%rdx), %xmm2               /* load x[i]        */
    vmulsd  %xmm0, %xmm2, %xmm2         /* xmm2 = a * x[i]  */
    vmovsd  %xmm2, (%rdx)               /* store back       */
    addq    $8, %rdx
    subq    $1, %rdi
    jne     .Lscalar

.Ldone:
    vzeroupper                          /* clear upper YMM state before return */
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
