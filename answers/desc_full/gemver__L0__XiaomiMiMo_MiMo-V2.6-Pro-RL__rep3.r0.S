/* gemver — x86-64 (System V ABI) implementation
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z);
 *
 * All floating point operations are performed in exactly the order the C
 * source specifies (updates of a scalar accumulator are kept serial), so the
 * results are bit-identical to a straightforward C evaluation, while the inner
 * loops are vectorised with AVX.
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        /* ---------------- prologue ---------------- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $72, %rsp

        /* incoming stack arguments move 120 bytes up */
        movq    128(%rsp), %rax         /* w */
        movq    %rax, 0(%rsp)
        movq    136(%rsp), %rax         /* x */
        movq    %rax, 8(%rsp)
        movq    144(%rsp), %rax         /* y */
        movq    %rax, 16(%rsp)
        movq    152(%rsp), %rax         /* z */
        movq    %rax, 24(%rsp)
        vmovsd  %xmm0, 32(%rsp)         /* alpha */
        vmovsd  %xmm1, 40(%rsp)         /* beta */

        movq    %rdi, %r12              /* n  */
        movq    %rsi, %r13              /* A  */
        movq    %rdx, %r14              /* u1 */
        movq    %rcx, %r15              /* v1 */
        movq    %r8,  %rbx              /* u2 */
        movq    %r9,  %rbp              /* v2 */

/* =========================================================
   1)  A[i*n+j] = (A[i*n+j] + u1[i]*v1[j]) + u2[i]*v2[j]
   ========================================================= */
        xorq    %r8, %r8                /* i = 0            */
        movq    %r13, %r9               /* row pointer      */
.L1_i:
        cmpq    %r12, %r8
        jge     .L1_done

        vbroadcastsd (%r14,%r8,8), %ymm0    /* u1[i] */
        vbroadcastsd (%rbx,%r8,8), %ymm1    /* u2[i] */

        movq    %r9, %rdi               /* A row start      */
        xorq    %rdx, %rdx              /* j = 0            */
        movq    %r12, %r10
        andq    $-8, %r10               /* jvec = n & ~7    */
        testq   %r10, %r10
        je      .L1_tail
        movq    %r10, %rcx
        shrq    $3, %rcx                /* groups of 8      */

.L1_vec:
        vmovupd (%r15,%rdx,8), %ymm2        /* v1[j..] */
        vmovupd 32(%r15,%rdx,8), %ymm3
        vmulpd  %ymm0, %ymm2, %ymm2         /* u1[i]*v1  */
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd (%rbp,%rdx,8), %ymm4        /* v2[j..] */
        vmovupd 32(%rbp,%rdx,8), %ymm5
        vmulpd  %ymm1, %ymm4, %ymm4         /* u2[i]*v2  */
        vmulpd  %ymm1, %ymm5, %ymm5
        vmovupd (%rdi,%rdx,8), %ymm6
        vmovupd 32(%rdi,%rdx,8), %ymm7
        vaddpd  %ymm2, %ymm6, %ymm6         /* A + u1v1  */
        vaddpd  %ymm3, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm6, %ymm6         /* + u2v2    */
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm6, (%rdi,%rdx,8)
        vmovupd %ymm7, 32(%rdi,%rdx,8)
        addq    $8, %rdx
        decq    %rcx
        jne     .L1_vec

.L1_tail:
        cmpq    %r12, %rdx
        jge     .L1_next
        vmovsd  (%r15,%rdx,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2          /* u1[i]*v1[j] */
        vmovsd  (%rbp,%rdx,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4          /* u2[i]*v2[j] */
        vmovsd  (%rdi,%rdx,8), %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdi,%rdx,8)
        incq    %rdx
        jmp     .L1_tail

.L1_next:
        leaq    (%r9,%r12,8), %r9       /* next row of A */
        incq    %r8
        jmp     .L1_i
.L1_done:

/* =========================================================
   2)  x[i] += (beta * A[j*n+i]) * y[j]
       (traversed as j-outer / i-inner -> row accesses of A)
   ========================================================= */
        movq    %r13, %rdi              /* A row pointer        */
        movq    8(%rsp), %rsi           /* x                    */
        movq    16(%rsp), %r9           /* y                    */
        vbroadcastsd 40(%rsp), %ymm10   /* beta                 */
        xorq    %r8, %r8                /* j = 0                */

.L2_j:
        cmpq    %r12, %r8
        jge     .L2_done

        vbroadcastsd (%r9,%r8,8), %ymm11    /* y[j]     */

        xorq    %rdx, %rdx              /* i = 0                */
        movq    %r12, %r10
        andq    $-4, %r10               /* n & ~3               */
        testq   %r10, %r10
        je      .L2_tail

.L2_vec:
        vmovupd (%rdi,%rdx,8), %ymm0        /* A[j][i..]     */
        vmulpd  %ymm10, %ymm0, %ymm0        /* beta*A        */
        vmulpd  %ymm11, %ymm0, %ymm0        /* *y[j]         */
        vmovupd (%rsi,%rdx,8), %ymm1        /* x[i..]        */
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%rdx,8)
        addq    $4, %rdx
        cmpq    %r10, %rdx
        jb      .L2_vec

.L2_tail:
        cmpq    %r12, %rdx
        jge     .L2_next
        vmovsd  (%rdi,%rdx,8), %xmm0
        vmulsd  40(%rsp), %xmm0, %xmm0      /* beta*A        */
        vmulsd  %xmm11, %xmm0, %xmm0        /* *y[j]         */
        vmovsd  (%rsi,%rdx,8), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rdx,8)
        incq    %rdx
        jmp     .L2_tail

.L2_next:
        leaq    (%rdi,%r12,8), %rdi         /* next row of A */
        incq    %r8
        jmp     .L2_j
.L2_done:

/* =========================================================
   3)  x[i] += z[i]
   ========================================================= */
        movq    8(%rsp), %rsi           /* x  */
        movq    24(%rsp), %rdi          /* z  */
        xorq    %rdx, %rdx
        movq    %r12, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .L3_tail

.L3_vec:
        vmovupd (%rsi,%rdx,8), %ymm0
        vmovupd (%rdi,%rdx,8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rdx,8)
        addq    $4, %rdx
        cmpq    %r10, %rdx
        jb      .L3_vec

.L3_tail:
        cmpq    %r12, %rdx
        jge     .L3_done
        vmovsd  (%rsi,%rdx,8), %xmm0
        vmovsd  (%rdi,%rdx,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rdx,8)
        incq    %rdx
        jmp     .L3_tail
.L3_done:

/* =========================================================
   4)  w[i] += (alpha * A[i*n+j]) * x[j]
       Rows are processed in blocks of 8; each SIMD lane holds a
       different row so the summation over j remains strictly serial
       for every accumulated row (bit exact).
   ========================================================= */
        movq    (%rsp), %r15            /* w                       */
        movq    8(%rsp), %r14           /* x                       */
        movq    %r12, %rbx
        shlq    $3, %rbx                /* row stride (bytes)      */
        xorq    %rbp, %rbp              /* iBase = 0               */
        vbroadcastsd 32(%rsp), %ymm2    /* alpha                   */

.L4_block:
        movq    %r12, %r10
        subq    %rbp, %r10              /* rows left               */
        cmpq    $8, %r10
        jl      .L4_tail

        movq    %rbp, %r10
        imulq   %r12, %r10              /* iBase*n                 */
        leaq    (%r13,%r10,8), %rax     /* &A[iBase][0]            */
        movq    %rax, %rcx
        addq    %rbx, %rcx
        movq    %rcx, %rdx
        addq    %rbx, %rdx
        movq    %rdx, %rsi
        addq    %rbx, %rsi
        movq    %rsi, %rdi
        addq    %rbx, %rdi
        movq    %rdi, %r8
        addq    %rbx, %r8
        movq    %r8, %r9
        addq    %rbx, %r9
        movq    %r9, %r10
        addq    %rbx, %r10

        vmovupd (%r15,%rbp,8), %ymm6        /* w[iBase..iBase+3] */
        vmovupd 32(%r15,%rbp,8), %ymm7      /* w[iBase+4..+7]    */
        xorq    %r11, %r11                  /* j = 0             */

.L4_j:
        vbroadcastsd (%r14,%r11,8), %ymm3   /* x[j]              */

        /* rows iBase .. iBase+3 */
        vmovq    (%rax,%r11,8), %xmm0
        vpinsrq  $1, (%rcx,%r11,8), %xmm0, %xmm0
        vmovq    (%rdx,%r11,8), %xmm1
        vpinsrq  $1, (%rsi,%r11,8), %xmm1, %xmm1
        vinsertf128 $1, %xmm1, %ymm0, %ymm0
        vmulpd   %ymm2, %ymm0, %ymm0        /* alpha * A */
        vmulpd   %ymm3, %ymm0, %ymm0        /*    * x[j] */
        vaddpd   %ymm0, %ymm6, %ymm6

        /* rows iBase+4 .. iBase+7 */
        vmovq    (%rdi,%r11,8), %xmm0
        vpinsrq  $1, (%r8,%r11,8), %xmm0, %xmm0
        vmovq    (%r9,%r11,8), %xmm1
        vpinsrq  $1, (%r10,%r11,8), %xmm1, %xmm1
        vinsertf128 $1, %xmm1, %ymm0, %ymm0
        vmulpd   %ymm2, %ymm0, %ymm0
        vmulpd   %ymm3, %ymm0, %ymm0
        vaddpd   %ymm0, %ymm7, %ymm7

        incq    %r11
        cmpq    %r12, %r11
        jl      .L4_j

        vmovupd  %ymm6, (%r15,%rbp,8)
        vmovupd  %ymm7, 32(%r15,%rbp,8)
        addq     $8, %rbp
        jmp      .L4_block

.L4_tail:
        cmpq    %r12, %rbp
        jge     .L4_done

        movq    %rbp, %r10
        imulq   %r12, %r10
        leaq    (%r13,%r10,8), %rsi     /* &A[i][0]        */
        vmovsd  (%r15,%rbp,8), %xmm4    /* acc = w[i]      */
        xorq    %r11, %r11

.L4_tail_j:
        cmpq    %r12, %r11
        jge     .L4_tail_store
        vmovsd  (%rsi,%r11,8), %xmm0
        vmulsd  32(%rsp), %xmm0, %xmm0      /* alpha * A[i][j] */
        vmulsd  (%r14,%r11,8), %xmm0, %xmm0 /*        * x[j]   */
        vaddsd  %xmm0, %xmm4, %xmm4
        incq    %r11
        jmp     .L4_tail_j

.L4_tail_store:
        vmovsd  %xmm4, (%r15,%rbp,8)
        incq    %rbp
        jmp     .L4_tail

.L4_done:

        /* ---------------- epilogue ---------------- */
        vzeroupper
        addq    $72, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .section .note.GNU-stack,"",@progbits
