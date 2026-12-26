/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes  y = A^T * (A * x)
 *   A   : m x n double matrix, row major, A[i*n + j]
 *   x   : n doubles (input)
 *   y   : n doubles (output, zeroed first)
 *   tmp : m doubles (scratch)
 *
 * GNU assembler, AT&T syntax, x86-64 System V.
 * Uses SSE2 + AVX only (no FMA, no AVX-512), no calls.
 *
 * Fix vs. previous version: the broadcast of tmp[i] into all lanes of
 * the update vector must use `vbroadcastsd` (loads only the double at
 * %r9).  The previously used `vmovddup ymm, m256` reads 32 bytes and
 * duplicates per 128-bit lane, so lanes 2/3 picked up tmp[i+1]
 * (initially uninitialized garbage), corrupting y.
 */

        .text
        .globl  atax
        .p2align 4
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* %rdi=m  %rsi=n  %rdx=A  %rcx=x  %r8=y  %r9=tmp */

        /* ---------------- y[0..n-1] = 0.0 ---------------- */
        vpxor   %xmm0, %xmm0, %xmm0     /* ymm0 = 0.0 */
        movq    %r8,  %r11              /* pointer into y */
        movq    %rsi, %r10              /* element count */
.Lzero8:
        cmpq    $8, %r10
        jl      .Lzero4
        vmovupd %ymm0, (%r11)
        vmovupd %ymm0, 32(%r11)
        addq    $64, %r11
        subq    $8, %r10
        jmp     .Lzero8
.Lzero4:
        cmpq    $4, %r10
        jl      .Lzero1
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        subq    $4, %r10
        jmp     .Lzero4
.Lzero1:
        testq   %r10, %r10
        jz      .Lzeroed
.Lzero1l:
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        decq    %r10
        jnz     .Lzero1l
.Lzeroed:

        /* %r14 = n & ~3 (vector-part length), %r15 = n & 3 (scalar tail) */
        movq    %rsi, %r14
        andq    $-4, %r14
        movq    %rsi, %r15
        andq    $3, %r15

        movq    %rdi, %rbx              /* rows remaining */
.Lrow:
        movq    %rdx, %r13              /* %r13 = base of current A row */

        /* -------- tmp[i] = sum_j A[i][j] * x[j] -------- */
        movq    %rcx, %rax              /* cursor into x */
        movq    %r14, %r11
        vpxor   %xmm0, %xmm0, %xmm0     /* accumulator 0 */
        vpxor   %xmm1, %xmm1, %xmm1     /* accumulator 1 */
        testq   %r14, %r14
        jz      .Ldotaill
.Ldot8:
        cmpq    $8, %r11
        jl      .Ldot4
        vmovupd (%rdx), %ymm4
        vmovupd (%rax), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vmovupd 32(%rdx), %ymm6
        vmovupd 32(%rax), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        addq    $64, %rdx
        addq    $64, %rax
        subq    $8, %r11
        jmp     .Ldot8
.Ldot4:
        cmpq    $4, %r11
        jl      .Ldotaill
        vmovupd (%rdx), %ymm4
        vmovupd (%rax), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %r11
        jmp     .Ldot8
.Ldotaill:
        vpxor   %xmm5, %xmm5, %xmm5     /* scalar-tail accumulator */
        testq   %r15, %r15
        jz      .Ldotdone
        movq    %r15, %r10
.Ldot1:
        vmovsd  (%rdx), %xmm4
        vmulsd  (%rax), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        addq    $8, %rdx
        addq    $8, %rax
        decq    %r10
        jnz     .Ldot1
.Ldotdone:
        /* horizontal reduction of ymm0 + ymm1 into a scalar, plus tail */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm2     /* xmm2 = (s0+s2, s1+s3) */
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2     /* full vector-part sum */
        vaddsd  %xmm5, %xmm2, %xmm0     /* add scalar-tail sum */
        vmovsd  %xmm0, (%r9)            /* store tmp[i] */
        vbroadcastsd (%r9), %ymm6       /* ymm6 = {tmp[i],tmp[i],tmp[i],tmp[i]} */
        addq    $8, %r9

        /* -------- y[j] += A[i][j] * tmp[i]  for j = 0..n-1 -------- */
        movq    %r13, %rdx              /* restart at beginning of A row */
        movq    %r8,  %r12              /* cursor into y */
        movq    %r14, %r11
        testq   %r14, %r14
        jz      .Lupd1chk
.Lupd8:
        cmpq    $8, %r11
        jl      .Lupd4
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm6, %ymm4, %ymm4
        vmovupd (%r12), %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r12)
        vmovupd 32(%rdx), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vmovupd 32(%r12), %ymm8
        vaddpd  %ymm7, %ymm8, %ymm8
        vmovupd %ymm8, 32(%r12)
        addq    $64, %rdx
        addq    $64, %r12
        subq    $8, %r11
        jmp     .Lupd8
.Lupd4:
        cmpq    $4, %r11
        jl      .Lupd1chk
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm6, %ymm4, %ymm4
        vmovupd (%r12), %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r12)
        addq    $32, %rdx
        addq    $32, %r12
        subq    $4, %r11
        jmp     .Lupd4
.Lupd1chk:
        testq   %r15, %r15
        jz      .Lnextrow
        movq    %r15, %r10
.Lupd1:
        vmovsd  (%rdx), %xmm4
        vmulsd  %xmm6, %xmm4, %xmm4     /* A[i][j] * tmp[i] */
        vaddsd  (%r12), %xmm4, %xmm4    /* += y[j] */
        vmovsd  %xmm4, (%r12)
        addq    $8, %rdx
        addq    $8, %r12
        decq    %r10
        jnz     .Lupd1
.Lnextrow:
        leaq    (%r13,%rsi,8), %rdx     /* advance to next row of A */
        decq    %rbx
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
