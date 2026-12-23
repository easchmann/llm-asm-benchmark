/*
 * gemver  --  x86-64 (System V ABI), GNU as, AT&T syntax
 *
 *   A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    = x[i]    + beta * sum_j A[j][i]*y[j]
 *   x[i]    = x[i]    + z[i]
 *   w[i]    = w[i]    + alpha * sum_j A[i][j]*x[j]
 *
 * AVX/AVX2 only (no AVX-512, no FMA), no external calls.
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        /* ---------------- prologue ---------------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = n                                 */
        movq    %rsi, %r12              /* r12 = A                                 */
        movq    56(%rsp), %r13          /* r13 = w   (6 pushes -> +48 to the args) */
        movq    64(%rsp), %r14          /* r14 = x                                 */
        movq    72(%rsp), %r15          /* r15 = y                                 */
        movq    80(%rsp), %rbp          /* rbp = z                                 */

        vmovapd %xmm0, %xmm15           /* xmm15 = alpha                           */
        vmovapd %xmm1, %xmm14           /* xmm14 = beta                            */

        movq    %rbx, %r11
        shlq    $3, %r11                /* r11 = 8*n  (A row stride in bytes)      */

        testq   %rbx, %rbx
        jle     .Ldone                  /* n <= 0 : nothing to do                  */

        /* unchanged argument registers: rdx = u1, rcx = v1, r8 = u2, r9 = v2 */

        /* ================================================================
         * Phase 1 :  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
         * ================================================================ */
        movq    %rbx, %rsi
        andq    $-4, %rsi               /* rsi = n4 = n & ~3                       */
        movq    %r12, %r10              /* r10 = pointer to A[i][0]                */
        movq    %rbx, %rdi              /* rdi = rows left                         */

.L1_row:
        vbroadcastsd (%rdx), %ymm3      /* c1 = u1[i]                              */
        vbroadcastsd (%r8), %ymm4       /* c2 = u2[i]                              */
        xorq    %rax, %rax              /* j = 0                                   */

.L1_vec:
        cmpq    %rsi, %rax
        jae     .L1_tail
        vmovupd (%rcx,%rax,8), %ymm1    /* v1[j..j+3]                              */
        vmulpd  %ymm3, %ymm1, %ymm1     /* u1[i]*v1[j..j+3]                        */
        vmovupd (%r10,%rax,8), %ymm0    /* A[i][j..j+3]                            */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r9,%rax,8), %ymm2     /* v2[j..j+3]                              */
        vmulpd  %ymm4, %ymm2, %ymm2     /* u2[i]*v2[j..j+3]                        */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rax,8)
        addq    $4, %rax
        jmp     .L1_vec

.L1_tail:                               /* 0..3 leftover columns, scalar          */
        cmpq    %rbx, %rax
        jae     .L1_rowend
        vmovsd  (%r10,%rax,8), %xmm0
        vmovsd  (%rcx,%rax,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r9,%rax,8), %xmm2
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rax,8)
        incq    %rax
        jmp     .L1_tail

.L1_rowend:
        addq    %r11, %r10              /* next row of A                           */
        addq    $8, %rdx                /* u1++                                    */
        addq    $8, %r8                 /* u2++                                    */
        decq    %rdi
        jnz     .L1_row

        /* ================================================================
         * Phase 2 (+3 fused) :  x[i] = (x[i] + beta*sum_j A[j][i]*y[j]) + z[i]
         * done blocks of 4 consecutive columns (contiguous in memory)
         * ================================================================ */
        vbroadcastsd %xmm14, %ymm4      /* ymm4 = beta (all 4 lanes)              */
        movq    %rbx, %r8
        andq    $-4, %r8                /* r8 = n4 (number of columns in vectors) */
        xorq    %rdi, %rdi              /* i0 = 0                                 */

.L2_block:
        cmpq    %r8, %rdi
        jae     .L2_tail
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0                                   */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1                                   */
        leaq    (%r12,%rdi,8), %rax     /* &A[0][i0]                              */
        xorq    %rsi, %rsi              /* j = 0                                  */

.L2_in:
        cmpq    %rbx, %rsi
        jae     .L2_red
        leaq    2(%rsi), %rdx
        cmpq    %rbx, %rdx
        ja      .L2_in1                 /* only one row left                      */
        vmovupd (%rax), %ymm2           /* A[j  ][i0..i0+3]                       */
        vmovupd (%rax,%r11,1), %ymm5    /* A[j+1][i0..i0+3]                       */
        vbroadcastsd (%r15,%rsi,8), %ymm3
        vbroadcastsd 8(%r15,%rsi,8), %ymm6
        vmulpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    %r11, %rax
        addq    %r11, %rax
        addq    $2, %rsi
        jmp     .L2_in

.L2_in1:
        vmovupd (%rax), %ymm2
        vbroadcastsd (%r15,%rsi,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    %r11, %rax
        incq    %rsi
        jmp     .L2_in

.L2_red:
        vaddpd  %ymm1, %ymm0, %ymm0     /* sum_j                                  */
        vmulpd  %ymm4, %ymm0, %ymm0     /* beta * sum                             */
        vmovupd (%r14,%rdi,8), %ymm2    /* x[i0..i0+3]                            */
        vaddpd  %ymm2, %ymm0, %ymm0     /* x + beta*sum                           */
        vmovupd (%rbp,%rdi,8), %ymm2    /* z[i0..i0+3]                            */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + z                                    */
        vmovupd %ymm0, (%r14,%rdi,8)
        addq    $4, %rdi
        jmp     .L2_block

.L2_tail:                               /* remaining n&3 columns, scalar          */
        cmpq    %rbx, %rdi
        jae     .L2_done
        vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0                                */
        leaq    (%r12,%rdi,8), %rax     /* &A[0][i]                               */
        xorq    %rsi, %rsi              /* j = 0                                  */

.L2_tin:
        cmpq    %rbx, %rsi
        jae     .L2_tred
        vmovsd  (%rax), %xmm1
        vmulsd  (%r15,%rsi,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r11, %rax
        incq    %rsi
        jmp     .L2_tin

.L2_tred:
        vmulsd  %xmm14, %xmm0, %xmm0    /* beta * sum                             */
        vmovsd  (%r14,%rdi,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* x[i] + beta*sum                        */
        vaddsd  (%rbp,%rdi,8), %xmm0, %xmm0  /* + z[i]                            */
        vmovsd  %xmm0, (%r14,%rdi,8)
        incq    %rdi
        jmp     .L2_tail

.L2_done:

        /* ================================================================
         * Phase 4 :  w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
         * ================================================================ */
        movq    %rbx, %rsi
        andq    $-4, %rsi               /* rsi = n4                               */
        movq    %r12, %rax              /* row pointer in A                       */
        movq    %r13, %rcx              /* w pointer                              */
        xorq    %rdi, %rdi              /* i = 0                                  */

.L4_row:
        cmpq    %rbx, %rdi
        jae     .L4_done
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0                                   */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1                                   */
        xorq    %r10, %r10              /* j = 0                                  */

.L4_vec:
        leaq    8(%r10), %r8
        cmpq    %rsi, %r8
        ja      .L4_vec1                /* fewer than 2 chunks left               */
        vmovupd (%rax,%r10,8), %ymm2    /* A[i][j..j+3]                           */
        vmovupd 32(%rax,%r10,8), %ymm5  /* A[i][j+4..j+7]                         */
        vmovupd (%r14,%r10,8), %ymm3    /* x[j..j+3]                              */
        vmovupd 32(%r14,%r10,8), %ymm6  /* x[j+4..j+7]                            */
        vmulpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $8, %r10
        jmp     .L4_vec

.L4_vec1:
        cmpq    %rsi, %r10
        jae     .L4_tail
        vmovupd (%rax,%r10,8), %ymm2
        vmovupd (%r14,%r10,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .L4_vec

.L4_tail:                               /* 0..3 leftover elements, scalar         */
        vxorpd  %xmm2, %xmm2, %xmm2     /* tail accumulator                       */

.L4_sin:
        cmpq    %rbx, %r10
        jae     .L4_red
        vmovsd  (%rax,%r10,8), %xmm3
        vmulsd  (%r14,%r10,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %r10
        jmp     .L4_sin

.L4_red:
        vaddpd    %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* high half                              */
        vaddpd    %xmm1, %xmm0, %xmm0   /* [l0+l2, l1+l3]                         */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1[0] = l1+l3                        */
        vaddsd    %xmm1, %xmm0, %xmm0   /* sum of the 4 lanes                     */
        vaddsd    %xmm2, %xmm0, %xmm0   /* + scalar tail                          */
        vmulsd    %xmm15, %xmm0, %xmm0  /* alpha * sum                            */
        vaddsd    (%rcx), %xmm0, %xmm0  /* w[i] + alpha*sum                       */
        vmovsd    %xmm0, (%rcx)
        addq    %r11, %rax              /* next row of A                          */
        addq    $8, %rcx                /* w++                                    */
        incq    %rdi
        jmp     .L4_row

        /* ---------------- epilogue ---------------- */
        /* pops must be the exact reverse of the pushes:
         *   push: rbx, rbp, r12, r13, r14, r15
         *   pop : r15, r14, r13, r12, rbp, rbx
         */
.L4_done:
        vzeroupper
.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section        .note.GNU-stack,"",@progbits
