/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 calling convention:
 *   n   : %rdi
 *   a   : %xmm0
 *   x   : %rdx
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1 (in place).
 *
 * Uses AVX (256-bit) for the bulk, 4-wide tail, scalar tail below 4 elements.
 * No external calls.  No AVX-512.
 */

    .text
    .globl scal
    .type scal, @function
    .p2align 4
scal:
    vbroadcastsd %xmm0, %ymm0         /* ymm0 = a,a,a,a                       */

    movq    %rdi, %rcx                /* rcx = remaining element count        */
    movq    %rdx, %r8                 /* r8  = running pointer into x         */

    /* ---- main loop: 16 doubles (4 ymm vectors) per iteration ------------ */
    cmpq    $16, %rcx
    jb      .Lmid

    .p2align 4
.Lloop16:
    vmovupd  0(%r8), %ymm1
    vmovupd 32(%r8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd 64(%r8), %ymm3
    vmovupd 96(%r8), %ymm4
    vmovupd %ymm1,  0(%r8)
    vmovupd %ymm2, 32(%r8)
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm3, 64(%r8)
    vmovupd %ymm4, 96(%r8)

    addq    $128, %r8
    subq    $16, %rcx
    cmpq    $16, %rcx
    jae     .Lloop16

.Lmid:
    /* ---- 4 doubles (1 ymm vector) per iteration ------------------------- */
    cmpq    $4, %rcx
    jb      .Ltail

    .p2align 4
.Lloop4:
    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $32, %r8
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lloop4

.Ltail:
    /* ---- scalar tail: 0..3 elements ------------------------------------ */
    testq   %rcx, %rcx
    jz      .Ldone

.Lloop1:
    vmulsd  (%r8), %xmm0, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $8, %r8
    decq    %rcx
    jnz     .Lloop1

.Ldone:
    vzeroupper                        /* keep upper halves clean for caller   */
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
