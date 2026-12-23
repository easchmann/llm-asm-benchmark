/* gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
 *
 *   A = A + u1*v1' + u2*v2'
 *   x = x + beta*A'*y + z
 *   w = w + alpha*A*x
 *
 * x86-64 SysV, AT&T syntax, AVX/AVX2 (no AVX-512, no external calls).
 *
 * GNU as: reg-args are rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1,
 *         rcx=v1, r8=u2, r9=v2;  stack args at 16(%rbp)=w, 24(%rbp)=x,
 *         32(%rbp)=y, 40(%rbp)=z.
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
        subq    $32, %rsp               /* scratch */

        movq    %rdi, %r12              /* n   */
        movq    %rsi, %rbx              /* A   */

        /* ymm0 = [alpha]*4 , ymm1 = [beta]*4  (lane 0 keeps the scalar) */
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp),  %ymm0
        vbroadcastsd 8(%rsp), %ymm1

        movq    %r12, %r14
        andq    $3, %r14                /* n & 3 : trailing scalar count */

/* ------------------------------------------------------------------ */
/* Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                      */
/* ------------------------------------------------------------------ */
        movq    %rbx, %rsi              /* row pointer              */
        xorq    %r13, %r13              /* i = 0                    */
.L1_out:
        cmpq    %r12, %r13
        jge     .L1_done

        vbroadcastsd (%rdx,%r13,8), %ymm2   /* u1[i] */
        vbroadcastsd (%r8,%r13,8),  %ymm3   /* u2[i] */

        xorq    %rax, %rax              /* j = 0 */
        movq    %r12, %r15
        shrq    $3, %r15                /* n>>3 chunks of 8 */
        testq   %r15, %r15
        je      .L1_four
.L1_v8:
        vmovupd (%rcx,%rax,8), %ymm4
        vmovupd 32(%rcx,%rax,8), %ymm5
        vmovupd (%r9,%rax,8), %ymm6
        vmovupd 32(%r9,%rax,8), %ymm7
        vmulpd  %ymm2, %ymm4, %ymm4         /* u1[i]*v1[j] */
        vmulpd  %ymm2, %ymm5, %ymm5
        vmulpd  %ymm3, %ymm6, %ymm6         /* u2[i]*v2[j] */
        vmulpd  %ymm3, %ymm7, %ymm7
        vmovupd (%rsi,%rax,8), %ymm8
        vmovupd 32(%rsi,%rax,8), %ymm9
        vaddpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm9, %ymm9
        vaddpd  %ymm7, %ymm9, %ymm9
        vmovupd %ymm8, (%rsi,%rax,8)
        vmovupd %ymm9, 32(%rsi,%rax,8)
        addq    $8, %rax
        decq    %r15
        jne     .L1_v8
.L1_four:
        testq   $4, %r12
        je      .L1_tail
        vmovupd (%rcx,%rax,8), %ymm4
        vmovupd (%r9,%rax,8), %ymm6
        vmulpd  %ymm2, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm6, %ymm6
        vmovupd (%rsi,%rax,8), %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm6, %ymm8, %ymm8
        vmovupd %ymm8, (%rsi,%rax,8)
        addq    $4, %rax
.L1_tail:
        testq   %r14, %r14
        je      .L1_next
        movq    %r14, %r10
.L1_sc:
        vmovsd  (%rsi,%rax,8), %xmm8
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        vmulsd  (%r9,%rax,8), %xmm3, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        vmovsd  %xmm8, (%rsi,%rax,8)
        incq    %rax
        decq    %r10
        jne     .L1_sc
.L1_next:
        leaq    (%rsi,%r12,8), %rsi     /* next row */
        incq    %r13
        jmp     .L1_out
.L1_done:

/* ------------------------------------------------------------------ */
/* Phase 2:  x[j] += beta*A[i][j]*y[i]  (all i),  then x[j] += z[j]     */
/* ------------------------------------------------------------------ */
        movq    24(%rbp), %rdi          /* x */
        movq    32(%rbp), %rdx          /* y */
        movq    %rbx, %rsi              /* row pointer */
        xorq    %r13, %r13
.L2_out:
        cmpq    %r12, %r13
        jge     .L2_done

        vbroadcastsd (%rdx,%r13,8), %ymm2   /* y[i] */

        xorq    %rax, %rax
        movq    %r12, %r15
        shrq    $3, %r15
        testq   %r15, %r15
        je      .L2_four
.L2_v8:
        vmovupd (%rsi,%rax,8), %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm5
        vmulpd  %ymm1, %ymm4, %ymm4         /* beta * A[i][j] */
        vmulpd  %ymm1, %ymm5, %ymm5
        vmulpd  %ymm2, %ymm4, %ymm4         /*        * y[i]  */
        vmulpd  %ymm2, %ymm5, %ymm5
        vmovupd (%rdi,%rax,8), %ymm6
        vmovupd 32(%rdi,%rax,8), %ymm7
        vaddpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm6, (%rdi,%rax,8)
        vmovupd %ymm7, 32(%rdi,%rax,8)
        addq    $8, %rax
        decq    %r15
        jne     .L2_v8
.L2_four:
        testq   $4, %r12
        je      .L2_tail
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  %ymm1, %ymm4, %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd (%rdi,%rax,8), %ymm6
        vaddpd  %ymm4, %ymm6, %ymm6
        vmovupd %ymm6, (%rdi,%rax,8)
        addq    $4, %rax
.L2_tail:
        testq   %r14, %r14
        je      .L2_next
        movq    %r14, %r10
.L2_sc:
        vmovsd  (%rsi,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%rdi,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi,%rax,8)
        incq    %rax
        decq    %r10
        jne     .L2_sc
.L2_next:
        leaq    (%rsi,%r12,8), %rsi
        incq    %r13
        jmp     .L2_out
.L2_done:

        /* x += z */
        movq    24(%rbp), %rdi          /* x */
        movq    40(%rbp), %r8           /* z */
        xorq    %rax, %rax
        movq    %r12, %r15
        shrq    $3, %r15
        testq   %r15, %r15
        je      .Lz_four
.Lz_v8:
        vmovupd (%rdi,%rax,8), %ymm4
        vaddpd  (%r8,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rdi,%rax,8)
        vmovupd 32(%rdi,%rax,8), %ymm5
        vaddpd  32(%r8,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, 32(%rdi,%rax,8)
        addq    $8, %rax
        decq    %r15
        jne     .Lz_v8
.Lz_four:
        testq   $4, %r12
        je      .Lz_tail
        vmovupd (%rdi,%rax,8), %ymm4
        vaddpd  (%r8,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rdi,%rax,8)
        addq    $4, %rax
.Lz_tail:
        testq   %r14, %r14
        je      .Lz_done
        movq    %r14, %r10
.Lz_sc:
        vmovsd  (%rdi,%rax,8), %xmm4
        vaddsd  (%r8,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi,%rax,8)
        incq    %rax
        decq    %r10
        jne     .Lz_sc
.Lz_done:

/* ------------------------------------------------------------------ */
/* Phase 3:  w[i] += alpha * (A[i] dot x)                              */
/* (alpha already folded into the per-lane product: exactly once)      */
/* ------------------------------------------------------------------ */
        movq    24(%rbp), %rdi          /* x */
        movq    16(%rbp), %rdx          /* w */
        movq    %rbx, %rsi              /* row pointer */
        xorq    %r13, %r13
.L3_out:
        cmpq    %r12, %r13
        jge     .L3_done

        vxorpd  %ymm4, %ymm4, %ymm4     /* acc0 */
        vxorpd  %ymm5, %ymm5, %ymm5     /* acc1 */
        vxorpd  %xmm9, %xmm9, %xmm9     /* scalar tail acc */

        xorq    %rax, %rax
        movq    %r12, %r15
        shrq    $3, %r15
        testq   %r15, %r15
        je      .L3_four
.L3_v8:
        vmovupd  (%rsi,%rax,8), %ymm2
        vmovupd  32(%rsi,%rax,8), %ymm3
        vmulpd   %ymm0, %ymm2, %ymm2         /* alpha * A[i][j] */
        vmulpd   %ymm0, %ymm3, %ymm3
        vmulpd   (%rdi,%rax,8), %ymm2, %ymm2  /*       * x[j]    */
        vmulpd   32(%rdi,%rax,8), %ymm3, %ymm3
        vaddpd   %ymm2, %ymm4, %ymm4
        vaddpd   %ymm3, %ymm5, %ymm5
        addq     $8, %rax
        decq     %r15
        jne      .L3_v8
.L3_four:
        testq    $4, %r12
        je       .L3_tail
        vmovupd  (%rsi,%rax,8), %ymm2
        vmulpd   %ymm0, %ymm2, %ymm2
        vmulpd   (%rdi,%rax,8), %ymm2, %ymm2
        vaddpd   %ymm2, %ymm4, %ymm4
        addq     $4, %rax
.L3_tail:
        testq    %r14, %r14
        je       .L3_sum
        movq     %r14, %r10
.L3_sc:
        vmulsd   (%rsi,%rax,8), %xmm0, %xmm2
        vmulsd   (%rdi,%rax,8), %xmm2, %xmm2
        vaddsd   %xmm2, %xmm9, %xmm9
        incq     %rax
        decq     %r10
        jne      .L3_sc
.L3_sum:
        vaddpd   %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm5
        vaddpd   %xmm5, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm5
        vaddsd   %xmm5, %xmm4, %xmm4
        vaddsd   %xmm9, %xmm4, %xmm4
        /* NOTE: alpha is already applied above - do NOT scale again */
        vaddsd   (%rdx,%r13,8), %xmm4, %xmm4
        vmovsd   %xmm4, (%rdx,%r13,8)
        leaq     (%rsi,%r12,8), %rsi
        incq     %r13
        jmp      .L3_out
.L3_done:

        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
