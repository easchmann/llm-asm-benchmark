/*  gemver  --  x86-64, System V AMD64 ABI, AT&T syntax, GNU assembler.
 *
 *  void gemver(long n, double alpha, double beta, double *A,
 *              const double *u1, const double *v1,
 *              const double *u2, const double *v2,
 *              double *w, double *x, const double *y, const double *z);
 *
 *  A is n x n, row major.  Results are bit-identical to the naive C loops:
 *      A[i][j] = ((A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j])       (vectorised, AVX)
 *      x[i]    = ((x[i] + beta * sum_j A[j][i]*y[j]) + z[i])    (scalar order)
 *      w[i]    = w[i] + alpha * sum_j A[i][j]*x[j]              (scalar order)
 *  No FMA is used, so products and sums round exactly as in C.
 *
 *  Register conventions (System V):
 *      rdi = n, xmm0 = alpha, xmm1 = beta,
 *      rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *      8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z.
 *  Saved: rbx, r12, r13, r14, r15  (40 bytes) => after the pushes
 *      48(%rsp) = w, 56(%rsp) = x, 64(%rsp) = y, 72(%rsp) = z.
 *  Kept for the whole function: r12 = n, r13 = 8*n, r14 = A, xmm14 = alpha,
 *      xmm15 = beta.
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

        vmovapd %xmm0, %xmm14               /* alpha */
        vmovapd %xmm1, %xmm15               /* beta  */
        movq    %rdi, %r12                  /* n */
        leaq    0(,%rdi,8), %r13            /* 8*n : A row stride in bytes */
        movq    %rsi, %r14                  /* A */

        testq   %r12, %r12
        jle     .Ldone

/* ------------------------------------------------------------------
 * Phase 1 :  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *   The AVX loop touches 4 columns (32 bytes) at a time; the remaining
 *   n mod 4 columns are done with an exact scalar tail (same rounding).
 *   rax = pointer into row i of A,  r15 = &u1[i],  rbx = &u2[i],
 *   rdx = &v1[j],  r8 = &v2[j],  rsi = rows left,  rdi = bytes left in row.
 *   NOTE: rax is advanced by exactly 8*n per row by the vector+tail loops,
 *   so at .Lp1_rowend it already points at row i+1; it must NOT be bumped.
 * ------------------------------------------------------------------ */
        movq    %rdx, %r15                  /* u1 base */
        movq    %r8,  %rbx                  /* u2 base */
        movq    %rcx, %rdx                  /* v1 running */
        movq    %r9,  %r8                   /* v2 running */
        movq    %r14, %rax                  /* A row pointer */
        movq    %r12, %rsi                  /* row counter */

.Lp1_row:
        vbroadcastsd (%r15), %ymm0          /* broadcast u1[i] */
        vbroadcastsd (%rbx), %ymm1          /* broadcast u2[i] */
        movq    %r13, %rdi                  /* 8*n bytes for this row */

.Lp1_vec:
        cmpq    $32, %rdi
        jl      .Lp1_tail0                  /* < 4 elements left */
        vmovupd (%rdx), %ymm2               /* v1[j..j+3] */
        vmovupd (%r8),  %ymm3               /* v2[j..j+3] */
        vmovupd (%rax), %ymm4               /* A[i][j..j+3] */
        vmulpd  %ymm2, %ymm0, %ymm5         /* u1[i]*v1[...] (own rounding) */
        vaddpd  %ymm5, %ymm4, %ymm4         /* A + u1*v1 */
        vmulpd  %ymm3, %ymm1, %ymm5         /* u2[i]*v2[...] */
        vaddpd  %ymm5, %ymm4, %ymm4         /* + u2*v2 */
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        addq    $32, %rdx
        addq    $32, %r8
        subq    $32, %rdi
        jmp     .Lp1_vec

.Lp1_tail0:
        vmovsd  (%r15), %xmm0               /* u1[i] scalar */
        vmovsd  (%rbx), %xmm1               /* u2[i] scalar */
.Lp1_tail:
        testq   %rdi, %rdi
        jz      .Lp1_rowend
        vmovsd  (%rdx), %xmm2               /* v1[j] */
        vmulsd  %xmm2, %xmm0, %xmm5
        vmovsd  (%r8),  %xmm3               /* v2[j] */
        vmulsd  %xmm3, %xmm1, %xmm6
        vmovsd  (%rax), %xmm4               /* A[i][j] */
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax
        addq    $8, %rdx
        addq    $8, %r8
        subq    $8, %rdi
        jmp     .Lp1_tail

.Lp1_rowend:
        /* %rax is already at the start of row i+1 (advanced by 8*n). */
        addq    $8, %r15                    /* next u1[i] */
        addq    $8, %rbx                    /* next u2[i] */
        subq    %r13, %rdx                  /* rewind v1 to its base */
        subq    %r13, %r8                   /* rewind v2 to its base */
        decq    %rsi
        jnz     .Lp1_row

/* ------------------------------------------------------------------
 * Phase 2 + 3 (fused) :
 *      x[i] = x[i] + beta * sum_j A[j][i]*y[j];   x[i] = x[i] + z[i]
 *   Single accumulator, j = 0 .. n-1 in increasing order.
 *   rsi = x, rbx = z, r15 = &A[i][0] column base, rdx = column walk
 *   (stride 8n), rcx = y walk, rdi = rows left, r10 = columns left.
 * ------------------------------------------------------------------ */
        movq    56(%rsp), %rsi              /* x */
        movq    72(%rsp), %rbx              /* z */
        movq    %r14, %r15                  /* A + 8*i (column i base) */
        movq    %r12, %rdi

.Lp2:
        vxorpd  %xmm0, %xmm0, %xmm0         /* s = +0.0 */
        movq    %r15, %rdx                  /* A[j*n+i] */
        movq    64(%rsp), %rcx              /* y */
        movq    %r12, %r10

.Lp2_inner:
        vmovsd  (%rdx), %xmm1               /* A[j][i] */
        vmovsd  (%rcx), %xmm2               /* y[j] */
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r13, %rdx                  /* next row of the column */
        addq    $8, %rcx
        decq    %r10
        jnz     .Lp2_inner

        vmulsd  %xmm15, %xmm0, %xmm2        /* beta * s */
        vmovsd  (%rsi), %xmm3               /* x[i] */
        vaddsd  %xmm2, %xmm3, %xmm3         /* x[i] + beta*s */
        vmovsd  (%rbx), %xmm4               /* z[i] */
        vaddsd  %xmm4, %xmm3, %xmm3         /* + z[i] */
        vmovsd  %xmm3, (%rsi)
        addq    $8, %rsi
        addq    $8, %rbx
        addq    $8, %r15                    /* next column base */
        decq    %rdi
        jnz     .Lp2

/* ------------------------------------------------------------------
 * Phase 4 :  w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
 *   rsi = w, rdx = row pointer of A (advances by 8 per element, i.e.
 *   lands on the next row after n steps), rcx = x walk, r15 = x base,
 *   rdi = rows left, r10 = columns left.
 * ------------------------------------------------------------------ */
        movq    48(%rsp), %rsi              /* w */
        movq    56(%rsp), %r15              /* x */
        movq    %r14, %rdx                  /* A row pointer */
        movq    %r12, %rdi

.Lp4:
        vxorpd  %xmm0, %xmm0, %xmm0         /* t = +0.0 */
        movq    %r15, %rcx                  /* x walk */
        movq    %r12, %r10

.Lp4_inner:
        vmovsd  (%rdx), %xmm1               /* A[i][j] */
        vmovsd  (%rcx), %xmm2               /* x[j] */
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %r10
        jnz     .Lp4_inner

        vmulsd  %xmm14, %xmm0, %xmm2        /* alpha * t */
        vmovsd  (%rsi), %xmm3               /* w[i] */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%rsi)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lp4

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
