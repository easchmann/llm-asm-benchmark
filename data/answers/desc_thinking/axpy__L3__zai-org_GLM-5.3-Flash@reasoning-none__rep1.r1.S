/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * Computes y[i] += a * x[i] for i in [0, n), in place.
 *
 * System V AMD64 (Linux) calling convention:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 *   %rdx  = y
 *
 * Uses only AVX (VEX, 128/256-bit) instructions. No AVX-512.
 * Leaf function: no stack frame, no calls, no callee-saved registers touched.
 */

    .text
    .p2align 4
    .globl  axpy
    .type   axpy, @function
axpy:
    /* Broadcast a into ymm1 = {a, a, a, a} (pure AVX1). */
    vmovddup    %xmm0, %xmm1                  /* xmm1 = {a, a}       */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1       /* ymm1 = {a, a, a, a} */

    /* Split n into full 16-double blocks and a remainder < 16. */
    movq        %rdi, %rax
    andq        $15,  %rax                    /* rax = n & 15 (tail)   */
    shrq        $4,   %rdi                    /* rdi = n >> 4 (blocks) */
    je          .Ltail

    /*
     * Main loop: 16 doubles (4 x 4 unaligned doubles) per iteration.
     * tmp = a * x + y
     */
.Lloop16:
    vmovupd       (%rsi),    %ymm2
    vmovupd     32(%rsi),    %ymm3
    vmovupd     64(%rsi),    %ymm4
    vmovupd     96(%rsi),    %ymm5
    vmulpd      %ymm1,       %ymm2, %ymm2
    vmulpd      %ymm1,       %ymm3, %ymm3
    vmulpd      %ymm1,       %ymm4, %ymm4
    vmulpd      %ymm1,       %ymm5, %ymm5
    vaddpd        (%rdx),    %ymm2, %ymm2
    vaddpd      32(%rdx),    %ymm3, %ymm3
    vaddpd      64(%rdx),    %ymm4, %ymm4
    vaddpd      96(%rdx),    %ymm5, %ymm5
    vmovupd     %ymm2,         (%rdx)
    vmovupd     %ymm3,       32(%rdx)
    vmovupd     %ymm4,       64(%rdx)
    vmovupd     %ymm5,       96(%rdx)
    addq        $128, %rsi
    addq        $128, %rdx
    decq        %rdi
    jne         .Lloop16

    /* Tail: rax elements remain, 0 <= rax < 16. */
.Ltail:
    testq       %rax, %rax
    je          .Ldone

    cmpq        $8, %rax
    jb          .Ltail4
    /* 8 doubles: 2 x ymm (32 bytes each) */
    vmovupd       (%rsi),    %ymm2
    vmovupd     32(%rsi),    %ymm3
    vmulpd      %ymm1,       %ymm2, %ymm2
    vmulpd      %ymm1,       %ymm3, %ymm3
    vaddpd        (%rdx),    %ymm2, %ymm2
    vaddpd      32(%rdx),    %ymm3, %ymm3
    vmovupd     %ymm2,         (%rdx)
    vmovupd     %ymm3,       32(%rdx)
    addq        $64,  %rsi
    addq        $64,  %rdx
    subq        $8,   %rax

.Ltail4:
    cmpq        $4, %rax
    jb          .Ltail2
    /* 4 doubles: 1 x ymm (32 bytes) */
    vmovupd       (%rsi),    %ymm2
    vmulpd      %ymm1,       %ymm2, %ymm2
    vaddpd        (%rdx),    %ymm2, %ymm2
    vmovupd     %ymm2,         (%rdx)
    addq        $32,  %rsi
    addq        $32,  %rdx
    subq        $4,   %rax

.Ltail2:
    cmpq        $2, %rax
    jb          .Lscalar
    /* 2 doubles: 1 x xmm (16 bytes) */
    vmovupd       (%rsi),    %xmm2
    vmulpd      %xmm1,       %xmm2, %xmm2
    vaddpd        (%rdx),    %xmm2, %xmm2
    vmovupd     %xmm2,         (%rdx)
    addq        $16,  %rsi
    addq        $16,  %rdx
    subq        $2,   %rax

.Lscalar:
    testq       %rax, %rax
    je          .Ldone
    /* At most 1 element remains here. */
    vmovsd        (%rsi),    %xmm2
    vmulsd      %xmm1,       %xmm2, %xmm2    /* a * x[i]    */
    vaddsd        (%rdx),    %xmm2, %xmm2    /* ... + y[i]  */
    vmovsd      %xmm2,         (%rdx)

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
