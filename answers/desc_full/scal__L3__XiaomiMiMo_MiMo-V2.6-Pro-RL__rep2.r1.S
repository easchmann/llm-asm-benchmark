/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 calling convention:
 *   n   : %rdi            (integer class, 1st arg)
 *   a   : %xmm0           (SSE class,     2nd arg)
 *   x   : %rsi            (integer class, 3rd arg !!)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 *
 * Uses AVX/AVX2 256-bit vectors for the bulk, a 4-wide vector tail,
 * and scalar SSE2 for the final 0..3 elements.  No calls, no AVX-512.
 */

    .text
    .globl scal
    .type scal, @function
    .p2align 4
scal:
    /* Broadcast a across all four lanes of ymm0 (low lane keeps a). */
    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %rcx                 /* rcx = remaining element count       */
    movq    %rsi, %r8                  /* r8  = running pointer into x        */

    /* ---- main loop: 8 doubles (2 ymm vectors) per iteration ------------ */
    cmpq    $8, %rcx
    jb      .Lvec4

    .p2align 4
.Lloop8:
    vmovupd  (%r8), %ymm1
    vmovupd 32(%r8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm1,  (%r8)
    vmovupd %ymm2, 32(%r8)
    addq    $64, %r8
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     .Lloop8

.Lvec4:
    /* ---- 4 doubles (1 ymm vector) ------------------------------------- */
    cmpq    $4, %rcx
    jb      .Ltail

    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $32, %r8
    subq    $4, %rcx

.Ltail:
    /* ---- scalar tail: 0..3 elements ----------------------------------- */
    testq   %rcx, %rcx
    jz      .Ldone

    .p2align 4
.Lloop1:
    vmulsd  (%r8), %xmm0, %xmm1         /* xmm0's low double is a           */
    vmovsd  %xmm1, (%r8)
    addq    $8, %r8
    subq    $1, %rcx
    jnz     .Lloop1

.Ldone:
    vzeroupper                          /* clean upper halves for the caller */
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
