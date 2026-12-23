/*
 * gemver — x86-64 AVX2 implementation   (System V AMD64 ABI)
 *
 *   A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *   x[c]    = x[c] + beta*sum_r A[r][c]*y[r] + z[c]
 *   w[i]    = w[i] + alpha*sum_c A[i][c]*x[c]
 *
 * The phases run strictly in that order (phase 2 uses the updated A,
 * phase 3 uses x after the A^T*y and z updates).
 *
 * ABI: rdi=n, xmm0=alpha, xmm1=beta,
 *      rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2,
 *      stack on entry:  w @ 8(%rsp), x @ 16(%rsp),
 *                      y @ 24(%rsp), z @ 32(%rsp)
 */

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 5 pushes = 40 bytes => stack args shift by 40 bytes */
        movq    48(%rsp), %r10          /* w */
        movq    56(%rsp), %r11          /* x */
        movq    64(%rsp), %rbx          /* y */
        movq    72(%rsp), %r12          /* z */

        movq    %rdi, %r15
        andq    $-4, %r15               /* vector length = n & -4 */

        /* =========================================================
         * Phase 1:  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
         * ========================================================= */
        xorq    %r14, %r14              /* row index i */
        movq    %rsi, %r13              /* pointer to A[i][0] */
.Lrow1:
        cmpq    %rdi, %r14
        jge     .Lphase2

        vbroadcastsd (%rdx,%r14,8), %ymm2      /* u1[i] */
        vbroadcastsd (%rdx,%r14,8), %ymm2      /* (keep ymm2 = u1[i]) */
        vbroadcastsd (%r8,%r14,8), %ymm3       /* u2[i] */
        vmovsd  (%rdx,%r14,8), %xmm6           /* scalar u1[i] */
        vmovsd  (%r8,%r14,8), %xmm7            /* scalar u2[i] */

        xorq    %rax, %rax              /* column index j */
        cmpq    %r15, %rax
        jge     .Ls1
.Lvec1:
        vmovupd (%r13,%rax,8), %ymm4            /* A[i][j..j+3] */
        vmovupd (%rcx,%rax,8), %ymm5            /* v1[j..j+3]  */
        vmulpd  %ymm2, %ymm5, %ymm5             /* u1[i]*v1[j] */
        vaddpd  %ymm4, %ymm5, %ymm4
        vmovupd (%r9,%rax,8), %ymm5             /* v2[j..j+3]  */
        vmulpd  %ymm3, %ymm5, %ymm5             /* u2[i]*v2[j] */
        vaddpd  %ymm4, %ymm5, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec1
.Ls1:
        cmpq    %rdi, %rax
        jge     .Lnext1
        vmovsd  (%r13,%rax,8), %xmm4
        vmovsd  (%rcx,%rax,8), %xmm5
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm4
        vmovsd  (%r9,%rax,8), %xmm5
        vmulsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls1
.Lnext1:
        leaq    (%r13,%rdi,8), %r13     /* next row of A */
        incq    %r14
        jmp     .Lrow1

        /* =========================================================
         * Phase 2a:  x = x + beta * A^T * y   (A is already updated)
         *   for each row r:  x[c] += (beta*y[r]) * A[r][c]
         * ========================================================= */
.Lphase2:
        xorq    %r14, %r14              /* row index r */
        movq    %rsi, %r13              /* pointer to A[r][0] */
.Lrow2:
        cmpq    %rdi, %r14
        jge     .Lphase3

        vbroadcastsd %xmm1, %ymm3              /* beta */
        vbroadcastsd (%rbx,%r14,8), %ymm2      /* y[r] */
        vmulpd  %ymm3, %ymm2, %ymm2            /* t = beta*y[r] */
        vmovsd  (%rbx,%r14,8), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6            /* scalar t */

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jge     .Ls2
.Lvec2:
        vmovupd (%r13,%rax,8), %ymm4            /* A[r][c..c+3] */
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r11,%rax,8), %ymm5            /* x[c..c+3]    */
        vaddpd  %ymm5, %ymm4, %ymm5
        vmovupd %ymm5, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec2
.Ls2:
        cmpq    %rdi, %rax
        jge     .Lnext2
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  %xmm6, %xmm4, %xmm4
        vmovsd  (%r11,%rax,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm5
        vmovsd  %xmm5, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls2
.Lnext2:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .Lrow2

        /* =========================================================
         * Phase 2b:  x = x + z
         * ========================================================= */
.Lphase3:
        xorq    %rax, %rax
        cmpq    %r15, %rax
        jge     .Ls3
.Lvec3:
        vmovupd (%r11,%rax,8), %ymm2
        vmovupd (%r12,%rax,8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec3
.Ls3:
        cmpq    %rdi, %rax
        jge     .Lphase4
        vmovsd  (%r11,%rax,8), %xmm2
        vmovsd  (%r12,%rax,8), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls3

        /* =========================================================
         * Phase 3:  w[i] = w[i] + alpha * dot(A[i], x)
         *
         * NOTE: the scalar tail accumulates in %xmm6.  Writing any
         * xmm register with a VEX-encoded instruction zeroes the
         * upper 128 bits of the matching ymm register, so folding
         * the tail into %xmm2 (=ymm2) would destroy lanes 2 and 3
         * of the vector accumulator.
         * ========================================================= */
.Lphase4:
        xorq    %r14, %r14              /* row index i */
        movq    %rsi, %r13              /* pointer to A[i][0] */
.Lrow4:
        cmpq    %rdi, %r14
        jge     .Ldone

        vpxor   %ymm2, %ymm2, %ymm2    /* vector dot accumulator */
        vxorpd  %xmm6, %xmm6, %xmm6    /* scalar-tail accumulator */

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jge     .Ls4
.Lvec4:
        vmovupd (%r13,%rax,8), %ymm4            /* A[i][j..j+3] */
        vmovupd (%r11,%rax,8), %ymm5            /* x[j..j+3]    */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm4, %ymm2
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec4
.Ls4:
        cmpq    %rdi, %rax
        jge     .Lred4
        vmovsd  (%r13,%rax,8), %xmm7
        vmulsd  (%r11,%rax,8), %xmm7, %xmm7
        vaddsd  %xmm6, %xmm7, %xmm6     /* scalar sum, does not touch ymm2 */
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls4
.Lred4:
        /* horizontal reduction of ymm2 + the scalar tail */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2             /* [s0+s2, s1+s3] */
        vhaddpd %xmm2, %xmm2, %xmm2             /* total in lane 0 */
        vaddsd  %xmm6, %xmm2, %xmm2             /* add tail sum    */
        vmulsd  %xmm0, %xmm2, %xmm2             /* alpha * dot     */
        vmovsd  (%r10,%r14,8), %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r14,8)

        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .Lrow4

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
