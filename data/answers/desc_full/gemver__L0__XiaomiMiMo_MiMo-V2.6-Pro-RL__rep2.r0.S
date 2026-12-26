/*
 * gemver:  x86-64 System V (Linux, GNU as, AT&T syntax), AVX / AVX2, leaf function.
 *
 *   void gemver(long n, double alpha, double beta,
 *               double *A, const double *u1, const double *v1,
 *               const double *u2, const double *v2,
 *               double *w, double *x, const double *y, const double *z);
 *
 * Incoming arguments:
 *   %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A, %rdx = u1,
 *   %rcx = v1, %r8 = u2, %r9 = v2
 *   stack (at function entry): 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
 *
 * The floating point updates are performed in exactly the same order as the C
 * code (each accumulator is started from the original element and the terms are
 * added in increasing j), so the results are bit identical to the reference.
 */

        .section .note.GNU-stack,"",@progbits

        .text
        .p2align 4

        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 6 pushes -> the stack arguments moved by 48 bytes */
        movq    %rdi, %r12              /* n     */
        movq    56(%rsp), %r13          /* w     */
        movq    64(%rsp), %r14          /* x     */
        movq    72(%rsp), %r15          /* y     */
        movq    80(%rsp), %rbx          /* z     */

        vbroadcastsd %xmm0, %ymm12      /* alpha in every lane */
        vbroadcastsd %xmm1, %ymm13      /* beta in every lane  */

        /* ==========================================================
           1)  A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
           (vectorised over j, per row)
           ========================================================== */
        movq    %rsi, %rbp              /* pA  (advances across rows) */
        movq    %r12, %rdi              /* i count                    */

.L1_i:
        vbroadcastsd (%rdx), %ymm0      /* u1[i] */
        vbroadcastsd (%r8),  %ymm1      /* u2[i] */
        addq    $8, %rdx
        addq    $8, %r8

        movq    %rcx, %rax              /* p1 = v1 */
        movq    %r9,  %r10              /* p2 = v2 */
        movq    %r12, %r11              /* j count */

        cmpq    $4, %r11
        jb      .L1_tail

.L1_j:
        vmovupd (%rax), %ymm3           /* v1[j..j+3] */
        vmovupd (%r10), %ymm4           /* v2[j..j+3] */
        vmovupd (%rbp), %ymm5           /* A row      */
        vmulpd  %ymm3, %ymm0, %ymm6     /* u1*v1      */
        vmulpd  %ymm4, %ymm1, %ymm7     /* u2*v2      */
        vaddpd  %ymm6, %ymm5, %ymm5     /* A + u1*v1  */
        vaddpd  %ymm7, %ymm5, %ymm5     /* + u2*v2    */
        vmovupd %ymm5, (%rbp)
        addq    $32, %rax
        addq    $32, %r10
        addq    $32, %rbp
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .L1_j

.L1_tail:
        testq   %r11, %r11
        jz      .L1_next
.L1_t:
        vmovsd  (%rax), %xmm3
        vmovsd  (%r10), %xmm4
        vmovsd  (%rbp), %xmm5
        vmulsd  %xmm3, %xmm0, %xmm6
        vmulsd  %xmm4, %xmm1, %xmm7
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm7, %xmm5, %xmm5
        vmovsd  %xmm5, (%rbp)
        addq    $8, %rax
        addq    $8, %r10
        addq    $8, %rbp
        decq    %r11
        jnz     .L1_t

.L1_next:
        decq    %rdi
        jnz     .L1_i

        /* ==========================================================
           2)  x[i] = x[i] + beta * A[j*n+i] * y[j]
           (vectorised over i, j loop runs in increasing order so every
            x[i] receives its terms in exactly the reference order)
           ========================================================== */
        movq    %rsi, %rbp              /* A + i*8 (i is the fast index) */
        movq    %r14, %r8               /* x pointer                     */
        movq    %r12, %rdi              /* i count                       */

.L2_i:
        cmpq    $4, %rdi
        jb      .L2_tail

        vmovupd (%r8), %ymm1            /* x[i..i+3]                      */
        movq    %r15, %rax              /* y                              */
        movq    %rbp, %r10              /* A + 0*n + i                    */
        movq    %r12, %r11              /* j count                        */

.L2_j:
        vmovupd (%r10), %ymm2           /* A[j*n+i .. +3] (contiguous)    */
        vmulpd  %ymm13, %ymm2, %ymm2    /* beta * A                       */
        vbroadcastsd (%rax), %ymm3      /* y[j]                           */
        vmulpd  %ymm3, %ymm2, %ymm2     /* * y[j]                         */
        vaddpd  %ymm2, %ymm1, %ymm1
        leaq    (%r10,%r12,8), %r10     /* next row of A                  */
        addq    $8, %rax                /* y[j++]                         */
        decq    %r11
        jnz     .L2_j

        vmovupd %ymm1, (%r8)
        addq    $32, %r8
        addq    $32, %rbp
        subq    $4, %rdi
        jmp     .L2_i

.L2_tail:
        testq   %rdi, %rdi
        jz      .L2_done
.L2_ti:
        vmovsd  (%r8), %xmm1
        movq    %r15, %rax
        movq    %rbp, %r10
        movq    %r12, %r11
.L2_tj:
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm13, %xmm2, %xmm2
        vmulsd  (%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        leaq    (%r10,%r12,8), %r10
        addq    $8, %rax
        decq    %r11
        jnz     .L2_tj
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8
        addq    $8, %rbp
        decq    %rdi
        jnz     .L2_ti

.L2_done:

        /* ==========================================================
           3)  x[i] = x[i] + z[i]
           ========================================================== */
        movq    %r14, %rax
        movq    %rbx, %r10
        movq    %r12, %rdi

.L3:
        cmpq    $4, %rdi
        jb      .L3_tail
        vmovupd (%rax), %ymm1
        vaddpd  (%r10), %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %r10
        subq    $4, %rdi
        jmp     .L3

.L3_tail:
        testq   %rdi, %rdi
        jz      .L3_done
.L3_t:
        vmovsd  (%rax), %xmm1
        vaddsd  (%r10), %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %r10
        decq    %rdi
        jnz     .L3_t

.L3_done:

        /* ==========================================================
           4)  w[i] = w[i] + alpha * A[i*n+j] * x[j]
           (vectorised over i; j runs upwards so every w[i] gets its
            terms exactly in reference order)
           ========================================================== */
        movq    %r13, %rbp              /* w pointer (current block)      */
        movq    %rsi, %r10              /* row i+0                        */
        leaq    (%rsi,%r12,8), %r11     /* row i+1                        */
        leaq    (%r11,%r12,8), %rcx     /* row i+2                        */
        leaq    (%rcx,%r12,8), %rdx     /* row i+3                        */
        movq    %r14, %rax              /* x                              */
        movq    %r12, %rdi              /* rows remaining                 */
        movq    %r12, %r8
        shlq    $2, %r8                 /* 4*n elements (row skip)        */

.L4_i:
        cmpq    $4, %rdi
        jb      .L4_tail

        vmovupd (%rbp), %ymm1           /* w[i..i+3]                      */
        xorq    %rbx, %rbx              /* j index                        */

.L4_j:
        vmovsd  (%r10,%rbx,8), %xmm4    /* A[i+0][j]                      */
        vmovhpd (%r11,%rbx,8), %xmm4, %xmm4
        vmovsd  (%rcx,%rbx,8), %xmm5    /* A[i+2][j]                      */
        vmovhpd (%rdx,%rbx,8), %xmm5, %xmm5
        vinsertf128 $1, %xmm5, %ymm4, %ymm4
        vmulpd  %ymm12, %ymm4, %ymm4    /* alpha * A                      */
        vbroadcastsd (%rax,%rbx,8), %ymm3 /* x[j]                         */
        vmulpd  %ymm3, %ymm4, %ymm4     /* * x[j]                         */
        vaddpd  %ymm4, %ymm1, %ymm1
        incq    %rbx
        cmpq    %rbx, %r12
        ja      .L4_j

        vmovupd %ymm1, (%rbp)
        addq    $32, %rbp
        leaq    (%r10,%r8,8), %r10
        leaq    (%r11,%r8,8), %r11
        leaq    (%rcx,%r8,8), %rcx
        leaq    (%rdx,%r8,8), %rdx
        subq    $4, %rdi
        jmp     .L4_i

.L4_tail:
        testq   %rdi, %rdi
        jz      .L4_done
.L4_ti:
        vmovsd  (%rbp), %xmm1
        movq    %r10, %r8               /* current row                    */
        xorq    %rbx, %rbx
.L4_tj:
        vmovsd  (%r8,%rbx,8), %xmm4
        vmulsd  %xmm12, %xmm4, %xmm4
        vmulsd  (%rax,%rbx,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        incq    %rbx
        cmpq    %rbx, %r12
        ja      .L4_tj
        vmovsd  %xmm1, (%rbp)
        addq    $8, %rbp
        leaq    (%r10,%r12,8), %r10
        decq    %rdi
        jnz     .L4_ti

.L4_done:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver
