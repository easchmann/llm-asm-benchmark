/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 *   A : n x m matrix, row major      (A[i*m + j])
 *   s : m elements   (output)
 *   p : m elements   (input)
 *   q : n elements   (output)
 *   r : n elements   (input)
 *
 * System V AMD64 entry:
 *   %rdi = m   %rsi = n   %rdx = A   %rcx = s
 *   %r8  = q   %r9  = p   8(%rsp) = r   (7th argument)
 *
 * Uses AVX / AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* grab the 7th argument BEFORE pushing anything */
        movq    8(%rsp), %r11              /* r */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx                 /* m                     */
        movq    %rsi, %rbp                 /* n (row counter)       */
        movq    %rdx, %r12                 /* A  (row pointer)      */
        movq    %rcx, %r13                 /* s                     */
        movq    %r8,  %r14                 /* q  (row pointer)      */
        movq    %r9,  %r15                 /* p                     */
        /* r11  = r (row pointer)                                   */

        /* ------------------------------------------------------ */
        /*  for (i = 0; i < m; i++) s[i] = 0.0;                    */
        /* ------------------------------------------------------ */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r13, %rdi
        movq    %rbx, %rsi
.Ls0_vec:
        cmpq    $8, %rsi
        jb      .Ls0_scal
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $8, %rsi
        jmp     .Ls0_vec
.Ls0_scal:
        testq   %rsi, %rsi
        jz      .Ls0_done
.Ls0_1:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rsi
        jnz     .Ls0_1
.Ls0_done:

        testq   %rbp, %rbp                 /* n <= 0 : nothing to do */
        jz      .Lexit

        movq    %rbx, %r10
        shlq    $3, %r10                   /* row stride = 8*m bytes */

        /* ------------------------------------------------------ */
        /*  for (i = 0; i < n; i++) { ... }                        */
        /* ------------------------------------------------------ */
.Lrow:
        vbroadcastsd (%r11), %ymm0         /* ymm0 = r[i] broadcast */

        vxorpd  %ymm1, %ymm1, %ymm1        /* q accumulator  (8 el) */
        vxorpd  %ymm2, %ymm2, %ymm2        /* q accumulator  (8 el) */
        vxorpd  %xmm14, %xmm14, %xmm14     /* q tail (4 wide)       */
        vxorpd  %xmm15, %xmm15, %xmm15     /* q tail (scalar)       */

        movq    %r12, %rdx                 /* A + i*m               */
        movq    %r13, %rdi                 /* s                     */
        movq    %r15, %rsi                 /* p                     */
        movq    %rbx, %rcx                 /* j remaining = m       */
        movq    %rcx, %r8
        shrq    $4, %r8                    /* 16 elements / step    */
        testq   %r8, %r8
        jz      .Ltail8

        .p2align 4
.Lloop16:
        /* 4 blocks of 8 doubles: s[j..j+31] and dot(s,q) shares A   */
        vmovupd (%rdx), %ymm5
        vmovupd (%rdi), %ymm6
        vmulpd  %ymm5, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, (%rdi)
        vmovupd (%rsi), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        vmovupd 32(%rdx), %ymm5
        vmovupd 32(%rdi), %ymm6
        vmulpd  %ymm5, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, 32(%rdi)
        vmovupd 32(%rsi), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        vmovupd 64(%rdx), %ymm5
        vmovupd 64(%rdi), %ymm6
        vmulpd  %ymm5, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, 64(%rdi)
        vmovupd 64(%rsi), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2

        vmovupd 96(%rdx), %ymm5
        vmovupd 96(%rdi), %ymm6
        vmulpd  %ymm5, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, 96(%rdi)
        vmovupd 96(%rsi), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2

        addq    $128, %rdx
        addq    $128, %rdi
        addq    $128, %rsi
        subq    $16, %rcx
        decq    %r8
        jnz     .Lloop16

        /* ------------------------------------------------------ */
        /*  tail with 8 doubles (at most one iteration)            */
        /* ------------------------------------------------------ */
.Ltail8:
        cmpq    $8, %rcx
        jb      .Ltail4

        vmovupd (%rdx), %ymm5
        vmovupd (%rdi), %ymm6
        vmulpd  %ymm5, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, (%rdi)
        vmovupd (%rsi), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        vmovupd 32(%rdx), %ymm5
        vmovupd 32(%rdi), %ymm6
        vmulpd  %ymm5, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, 32(%rdi)
        vmovupd 32(%rsi), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        addq    $64, %rdx
        addq    $64, %rdi
        addq    $64, %rsi
        subq    $8, %rcx

        /* ------------------------------------------------------ */
        /*  tail with 4 doubles (at most one iteration)            */
        /* ------------------------------------------------------ */
.Ltail4:
        cmpq    $4, %rcx
        jb      .Ltail1

        vmovupd (%rdx), %xmm5
        vmovupd (%rdi), %xmm6
        vmulpd  %xmm5, %xmm0, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6
        vmovupd %xmm6, (%rdi)
        vmovupd (%rsi), %xmm6
        vmulpd  %xmm5, %xmm6, %xmm7
        vaddpd  %xmm7, %xmm14, %xmm14

        addq    $32, %rdx
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx

        /* ------------------------------------------------------ */
        /*  scalar tail (0 .. 3 elements)                          */
        /* ------------------------------------------------------ */
.Ltail1:
        testq   %rcx, %rcx
        jz      .Lqsum
.Lloop1:
        vmovsd  (%rdx), %xmm5
        vmovsd  (%rdi), %xmm6
        vmulsd  %xmm5, %xmm0, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdi)
        vmovsd  (%rsi), %xmm6
        vmulsd  %xmm5, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm15, %xmm15

        addq    $8, %rdx
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lloop1

        /* ------------------------------------------------------ */
        /*  horizontal fold and store q[i]                         */
        /* ------------------------------------------------------ */
.Lqsum:
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm3        /* 2 partial sums */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm4        /* 2 partial sums */
        vaddpd  %xmm4, %xmm3, %xmm3        /* [P0, P1]       */
        vhaddpd %xmm3, %xmm3, %xmm3        /* P0+P1          */

        vhaddpd %xmm14, %xmm14, %xmm14     /* [x01, x23, ...] */
        vpermilpd $1, %xmm14, %xmm4        /* [x23, x01, ...] */
        vaddsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm4, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm3, %xmm3
        vmovsd  %xmm3, (%r14)              /* q[i] = ... */

        addq    %r10, %r12                 /* next row of A */
        addq    $8, %r11                   /* r++           */
        addq    $8, %r14                   /* q++           */
        decq    %rbp
        jnz     .Lrow

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   bicg, .-bicg
