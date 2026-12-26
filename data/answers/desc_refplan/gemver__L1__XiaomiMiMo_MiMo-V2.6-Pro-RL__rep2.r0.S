/* gemver — x86-64 assembly (GNU assembler, AT&T syntax, System V AMD64 ABI)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z);
 *
 * Register use:
 *   rdi  = n                (kept for the whole function)
 *   xmm0 = alpha, xmm1 = beta (kept)
 *   r15  = n & -4           (limit of the vectorized part of the loops)
 *   rsi  = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2   (r8/r9/rdx/rcx used in step 1)
 *   r13  = ptr to current row of A, r14 = row index, rax = column index
 *   r10  = w, r11 = x, rbx = y, r12 = z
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

        /* the 5 pushes (40 bytes) shift the stack arguments down */
        movq    48(%rsp), %r10              /* r10 = w */
        movq    56(%rsp), %r11              /* r11 = x */
        movq    64(%rsp), %rbx              /* rbx = y */
        movq    72(%rsp), %r12              /* r12 = z */

        movl    %edi, %r15d
        andl    $-4, %r15d                  /* r15 = n & -4 */

/* --------------------------------------------------------------------
 * step 1:  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
        xorq    %r14, %r14                  /* i = 0 */
        movq    %rsi, %r13                  /* r13 -> A row i */
.L1_row:
        cmpq    %rdi, %r14
        jge     .L1_done

        vbroadcastsd (%rdx,%r14,8), %ymm2  /* ymm2 = u1[i] */
        vbroadcastsd (%r8,%r14,8), %ymm3   /* ymm3 = u2[i] */

        xorq    %rax, %rax                  /* j = 0 */
        testl   %r15d, %r15d
        jz      .L1_tail
.L1_vec:
        vmovupd (%rcx,%rax,8), %ymm4        /* v1[j..j+3] */
        vmovupd (%r9,%rax,8), %ymm5         /* v2[j..j+3] */
        vmovupd (%r13,%rax,8), %ymm6        /* A[i][j..j+3] */
        vmulpd  %ymm4, %ymm2, %ymm7         /* u1[i]*v1[j..] */
        vaddpd  %ymm7, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm3, %ymm7         /* u2[i]*v2[j..] */
        vaddpd  %ymm7, %ymm6, %ymm6
        vmovupd %ymm6, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .L1_vec
.L1_tail:
        cmpq    %rdi, %rax
        jge     .L1_next
        vmovsd  (%r13,%rax,8), %xmm6
        vmovsd  (%rcx,%rax,8), %xmm7
        vmulsd  %xmm7, %xmm2, %xmm7          /* u1[i]*v1[j] */
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  (%r9,%rax,8), %xmm7
        vmulsd  %xmm7, %xmm3, %xmm7          /* u2[i]*v2[j] */
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%r13,%rax,8)
        addq    $1, %rax
        jmp     .L1_tail
.L1_next:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .L1_row
.L1_done:

/* --------------------------------------------------------------------
 * step 2:  x[c] += beta * A[r][c] * y[r]      (x += beta * A^T * y)
 * ------------------------------------------------------------------ */
        xorq    %r14, %r14                  /* r = 0 */
        movq    %rsi, %r13
.L2_row:
        cmpq    %rdi, %r14
        jge     .L2_done

        vmovsd  (%rbx,%r14,8), %xmm7        /* y[r] */
        vmulsd  %xmm1, %xmm7, %xmm7         /* beta * y[r] */
        vbroadcastsd %xmm7, %ymm2           /* ymm2 = t */

        xorq    %rax, %rax
        testl   %r15d, %r15d
        jz      .L2_tail
.L2_vec:
        vmovupd (%r11,%rax,8), %ymm4        /* x[c..c+3] */
        vmovupd (%r13,%rax,8), %ymm5        /* A[r][c..c+3] */
        vmulpd  %ymm5, %ymm2, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .L2_vec
.L2_tail:
        cmpq    %rdi, %rax
        jge     .L2_next
        vmovsd  (%r11,%rax,8), %xmm4
        vmovsd  (%r13,%rax,8), %xmm5
        vmulsd  %xmm5, %xmm2, %xmm5          /* t * A[r][c] */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        addq    $1, %rax
        jmp     .L2_tail
.L2_next:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .L2_row
.L2_done:

/* --------------------------------------------------------------------
 * step 3:  x[c] += z[c]
 * ------------------------------------------------------------------ */
        xorq    %rax, %rax
        testl   %r15d, %r15d
        jz      .L3_tail
.L3_vec:
        vmovupd (%r11,%rax,8), %ymm2
        vmovupd (%r12,%rax,8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .L3_vec
.L3_tail:
        cmpq    %rdi, %rax
        jge     .L3_done
        vmovsd  (%r11,%rax,8), %xmm2
        vmovsd  (%r12,%rax,8), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        addq    $1, %rax
        jmp     .L3_tail
.L3_done:

/* --------------------------------------------------------------------
 * step 4:  w[i] += alpha * sum_j A[i][j] * x[j]
 * ------------------------------------------------------------------ */
        xorq    %r14, %r14                  /* i = 0 */
        movq    %rsi, %r13
.L4_row:
        cmpq    %rdi, %r14
        jge     .L4_done

        vpxor   %ymm2, %ymm2, %ymm2         /* vector accumulator */
        vxorpd  %xmm7, %xmm7, %xmm7         /* scalar tail accumulator */

        xorq    %rax, %rax
        testl   %r15d, %r15d
        jz      .L4_tail
.L4_vec:
        vmovupd (%r13,%rax,8), %ymm4        /* A[i][j..j+3] */
        vmovupd (%r11,%rax,8), %ymm5        /* x[j..j+3] */
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .L4_vec
.L4_tail:
        cmpq    %rdi, %rax
        jge     .L4_reduce
        vmovsd  (%r13,%rax,8), %xmm4
        vmovsd  (%r11,%rax,8), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        addq    $1, %rax
        jmp     .L4_tail
.L4_reduce:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2         /* xmm2[0] = sum of 4 lanes */
        vaddsd  %xmm7, %xmm2, %xmm2         /* + scalar tail */
        vmulsd  %xmm0, %xmm2, %xmm2         /* * alpha */
        vmovsd  (%r10,%r14,8), %xmm4        /* w[i] */
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%r14,8)

        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .L4_row
.L4_done:

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
