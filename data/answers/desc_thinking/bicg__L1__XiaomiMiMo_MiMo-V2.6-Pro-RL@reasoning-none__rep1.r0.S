/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m row-major double matrix:
 *     A[i][j] == A[i*m + j]
 * s, p : length m     (s is output / zeroed)
 * q, r : length n     (q is output)
 *
 * Computes:
 *     s[] == 0
 *     for i in [0, n):
 *         q[i] = sum_j A[i][j]*p[j]
 *         for j in [0, m):
 *             s[j] += r[i] * A[i][j]
 *
 * x86-64 System V, GNU as (AT&T syntax).
 * Uses AVX / FMA (no AVX-512). No external calls.
 */
    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Register allocation:
     *   r12 = m
     *   r13 = n
     *   r14 = pointer to current A row
     *   r15 = s (base)
     *   rbp = pointer to current r[i]
     *   r8  = pointer to current q[i]
     *   r9  = p (base)
     */
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq  48(%rsp), %rbp

    /* ---------------- zero out s (m doubles) ---------------- */
    vpxor    %ymm0, %ymm0, %ymm0
    movq     %r12, %rax           /* rax = m */
    movq     %r15, %rdi           /* rdi = s */
    movq     %rax, %rcx           /* rcx = m (for tail) */
    shrq     $2, %rax
    testq    %rax, %rax
    jz       .Lzs_tail
.Lzs_vec:
    vmovupd  %ymm0, (%rdi)
    addq     $32, %rdi
    decq     %rax
    jnz      .Lzs_vec
.Lzs_tail:
    andq     $3, %rcx
    testq    %rcx, %rcx
    jz       .Lzs_done
.Lzs_tloop:
    vmovsd   %xmm0, (%rdi)
    addq     $8, %rdi
    decq     %rcx
    jnz      .Lzs_tloop
.Lzs_done:

    /* ---------------- main loop over rows ---------------- */
    xorq     %r10, %r10           /* i = 0 */

.Lrow_loop:
    /* r_i = r[i]; broadcast across ymm15 */
    vmovsd         (%rbp), %xmm1
    vbroadcastsd   %xmm1, %ymm15

    movq     %r14, %rax           /* rax = &A[i][0] */
    movq     %r15, %rcx           /* rcx = &s[0]    */
    movq     %r9,  %rdx           /* rdx = &p[0]    */
    movq     %r12, %rsi           /* rsi = m        */

    vpxor    %ymm2, %ymm2, %ymm2  /* q accumulator low  */
    vpxor    %ymm3, %ymm3, %ymm3  /* q accumulator high */

    /* 8-wide (2 x ymm) chunk loop */
    movq     %rsi, %rdi
    shrq     $3, %rdi
    testq    %rdi, %rdi
    jz       .Lw8_done
.Lw8_loop:
    vmovupd           (%rax), %ymm4
    vmovupd         32(%rax), %ymm5
    vmovupd           (%rdx), %ymm6
    vmovupd         32(%rdx), %ymm7

    vfmadd231pd %ymm6, %ymm4, %ymm2     /* q_lo += A_lo * p_lo */
    vfmadd231pd %ymm7, %ymm5, %ymm3     /* q_hi += A_hi * p_hi */

    vmulpd   %ymm15, %ymm4, %ymm8       /* r_i * A_lo */
    vmulpd   %ymm15, %ymm5, %ymm9       /* r_i * A_hi */

    vmovupd           (%rcx), %ymm10
    vmovupd         32(%rcx), %ymm11
    vaddpd   %ymm8, %ymm10, %ymm10
    vaddpd   %ymm9, %ymm11, %ymm11
    vmovupd  %ymm10,        (%rcx)
    vmovupd  %ymm11,      32(%rcx)

    addq     $64, %rax
    addq     $64, %rdx
    addq     $64, %rcx
    decq     %rdi
    jnz      .Lw8_loop
.Lw8_done:

    /* 4-wide chunk (if >= 4 remain) */
    movq     %rsi, %rdi
    andq     $7, %rdi
    cmpq     $4, %rdi
    jb       .Lw1_prep

    vmovupd  (%rax), %ymm4
    vmovupd  (%rdx), %ymm6
    vfmadd231pd %ymm6, %ymm4, %ymm2
    vmulpd   %ymm15, %ymm4, %ymm8
    vmovupd  (%rcx), %ymm10
    vaddpd   %ymm8, %ymm10, %ymm10
    vmovupd  %ymm10, (%rcx)
    addq     $32, %rax
    addq     $32, %rdx
    addq     $32, %rcx
    subq     $4, %rdi

.Lw1_prep:
    testq    %rdi, %rdi
    jz       .Lw1_done
.Lw1_loop:
    vmovsd   (%rax), %xmm4
    vmovsd   (%rdx), %xmm6
    vmulsd   %xmm6, %xmm4, %xmm8
    vaddsd   %xmm8, %xmm2, %xmm2
    vmulsd   %xmm15, %xmm4, %xmm9
    vmovsd   (%rcx), %xmm10
    vaddsd   %xmm9, %xmm10, %xmm10
    vmovsd   %xmm10, (%rcx)
    addq     $8, %rax
    addq     $8, %rdx
    addq     $8, %rcx
    decq     %rdi
    jnz      .Lw1_loop
.Lw1_done:

    /* Horizontal sum of q accumulator -> q[i] */
    vaddpd   %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd   %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd   %xmm3, %xmm2, %xmm2
    vmovsd   %xmm2, (%r8)

    /* advance row pointers */
    movq     %r12, %rax
    shlq     $3, %rax              /* m * sizeof(double) */
    addq     %rax, %r14            /* A += row stride    */
    addq     $8, %rbp              /* r++                */
    addq     $8, %r8               /* q++                */

    incq     %r10
    cmpq     %r13, %r10
    jl       .Lrow_loop

    /* ---------------- epilogue ---------------- */
    vzeroupper
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbp
    ret
    .size bicg, .-bicg
