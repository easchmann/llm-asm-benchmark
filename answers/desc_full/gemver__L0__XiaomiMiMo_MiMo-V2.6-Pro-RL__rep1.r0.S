/*
 *  gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
 *
 *  AVX2 implementation.  All floating point operations are performed in the
 *  same order (and with the same rounding) as the reference C code.
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack args : 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z */
        /* ymm11 = alpha, ymm10 = beta  (never clobbered) */
        vbroadcastsd    %xmm0, %ymm11
        vbroadcastsd    %xmm1, %ymm10

        movq    %rdi, %r12              /* r12 = n                    */
        movq    %rsi, %rbx              /* rbx = A base               */
        movq    %rdi, %r11              /* remaining rows             */
        /* rsi = A row ptr, rdx = u1, r8 = u2, rcx = v1, r9 = v2        */

        /* ----------------------------------------------------------------
         * Phase 1:  A[i][j] = ((A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j])
         * ---------------------------------------------------------------- */
.Lp1_row:
        vmovsd          (%rdx), %xmm0
        vbroadcastsd    %xmm0, %ymm13           /* u1[i] */
        vmovsd          (%r8),  %xmm0
        vbroadcastsd    %xmm0, %ymm12           /* u2[i] */

        leaq    (%rsi,%r12,8), %r10             /* end of current row   */
        movq    %rcx, %r13                      /* v1 walk              */
        movq    %r9,  %r14                      /* v2 walk              */
        movq    %rsi, %r15                      /* A walk               */

.Lp1_vec:
        leaq    32(%r15), %rax
        cmpq    %r10, %rax
        ja      .Lp1_tail
        vmovupd (%r15), %ymm0
        vmulpd  (%r13), %ymm13, %ymm1           /* u1[i]*v1[j..]        */
        vaddpd  %ymm1,  %ymm0, %ymm0            /* A + u1v1             */
        vmulpd  (%r14), %ymm12, %ymm1           /* u2[i]*v2[j..]        */
        vaddpd  %ymm1,  %ymm0, %ymm0            /* (A+u1v1) + u2v2      */
        vmovupd %ymm0, (%r15)
        addq    $32, %r15
        addq    $32, %r13
        addq    $32, %r14
        jmp     .Lp1_vec

.Lp1_tail:
        cmpq    %r10, %r15
        jae     .Lp1_row_next
        movq    %r10, %rax
        subq    %r15, %rax
        shrq    $3, %rax                        /* 1..3 elements        */
.Lp1_scalar:
        vmovsd  (%r15), %xmm0
        vmulsd  (%r13), %xmm13, %xmm1
        vaddsd  %xmm1,  %xmm0, %xmm0
        vmulsd  (%r14), %xmm12, %xmm1
        vaddsd  %xmm1,  %xmm0, %xmm0
        vmovsd  %xmm0, (%r15)
        addq    $8, %r15
        addq    $8, %r13
        addq    $8, %r14
        decq    %rax
        jnz     .Lp1_scalar

.Lp1_row_next:
        movq    %r10, %rsi                      /* next row (= old end) */
        addq    $8, %rdx                        /* u1++                 */
        addq    $8, %r8                         /* u2++                 */
        decq    %r11
        jnz     .Lp1_row

        /* ----------------------------------------------------------------
         * Phase 2:  x[i] += (beta * A[j][i]) * y[j]
         * (j outer / i inner keeps the per-element addition order of the
         *  original loop while making the inner access contiguous)
         * ---------------------------------------------------------------- */
        movq    %rbx, %rsi                      /* A row pointer        */
        movq    32(%rbp), %rdx                  /* y pointer            */
        movq    24(%rbp), %r9                   /* x base               */
        movq    %r12, %r11                      /* rows left            */

.Lp2_row:
        vmovsd          (%rdx), %xmm4
        vbroadcastsd    %xmm4, %ymm4            /* y[j]                 */
        movq    %r9,  %r8                       /* x walk               */
        movq    %rsi, %rcx                      /* A walk               */
        leaq    (%rsi,%r12,8), %r10             /* row end              */

.Lp2_vec:
        leaq    32(%rcx), %rax
        cmpq    %r10, %rax
        ja      .Lp2_tail
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm10, %ymm0, %ymm1            /* beta * A             */
        vmulpd  %ymm4,  %ymm1, %ymm1            /* (beta*A) * y[j]      */
        vaddpd  (%r8),  %ymm1, %ymm1            /* x + product          */
        vmovupd %ymm1, (%r8)
        addq    $32, %rcx
        addq    $32, %r8
        jmp     .Lp2_vec

.Lp2_tail:
        cmpq    %r10, %rcx
        jae     .Lp2_row_next
        movq    %r10, %rax
        subq    %rcx, %rax
        shrq    $3, %rax
.Lp2_scalar:
        vmovsd  (%rcx), %xmm0
        vmulsd  %xmm10, %xmm0, %xmm0            /* beta * A             */
        vmulsd  %xmm4,  %xmm0, %xmm0            /* (beta*A) * y[j]      */
        vaddsd  (%r8),  %xmm0, %xmm0            /* x + product          */
        vmovsd  %xmm0, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rax
        jnz     .Lp2_scalar

.Lp2_row_next:
        movq    %r10, %rsi                      /* next row             */
        addq    $8, %rdx                        /* y++                  */
        decq    %r11
        jnz     .Lp2_row

        /* ----------------------------------------------------------------
         * Phase 3:  x[i] += z[i]
         * ---------------------------------------------------------------- */
        movq    24(%rbp), %r8                   /* x pointer            */
        movq    40(%rbp), %r9                   /* z pointer            */
        movq    %r12, %r11

.Lp3_vec:
        cmpq    $4, %r11
        jb      .Lp3_tail
        vmovupd (%r8), %ymm0
        vaddpd  (%r9),  %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %r11
        jmp     .Lp3_vec

.Lp3_tail:
        testq   %r11, %r11
        jz      .Lp3_done
.Lp3_scalar:
        vmovsd  (%r8), %xmm0
        vaddsd  (%r9),  %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     .Lp3_scalar

.Lp3_done:

        /* ----------------------------------------------------------------
         * Phase 4:  w[i] += (alpha * A[i][j]) * x[j]
         * (per-row accumulation kept strictly sequential over j)
         * ---------------------------------------------------------------- */
        movq    16(%rbp), %r9                   /* w pointer            */
        movq    %rbx, %rdx                      /* A row pointer        */
        movq    %r12, %r11                      /* rows left            */

.Lp4_row:
        movq    24(%rbp), %rsi                  /* x base               */
        vmovsd  (%r9), %xmm5                    /* s = w[i]             */
        movq    %rdx, %rcx                      /* A walk               */
        leaq    (%rcx,%r12,8), %r10             /* row end              */
        movq    %r12, %r8                       /* columns left         */

.Lp4_col:
        vmovsd  (%rcx), %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0            /* alpha * A            */
        vmulsd  (%rsi), %xmm0, %xmm0            /* (alpha*A) * x[j]     */
        vaddsd  %xmm0,  %xmm5, %xmm5            /* s += term            */
        addq    $8, %rcx
        addq    $8, %rsi
        decq    %r8
        jnz     .Lp4_col

        vmovsd  %xmm5, (%r9)                    /* w[i] = s             */
        movq    %r10, %rdx                      /* next row             */
        addq    $8, %r9
        decq    %r11
        jnz     .Lp4_row

        /* -------------------------- epilogue -------------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gemver, .-gemver
