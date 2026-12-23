/* gemver(long n, double alpha, double beta, double *A,
          const double *u1, const double *v1,
          const double *u2, const double *v2,
          double *w, double *x, const double *y, const double *z)

   Computes, in order:
     A = A + u1*v1^T + u2*v2^T
     x = x + beta * A^T * y + z
     w = w + alpha * A * x

   System V calling convention:
     rdi = n,  xmm0 = alpha,  xmm1 = beta
     rsi = A,  rdx = u1,  rcx = v1,  r8 = u2,  r9 = v2
     w, x, y, z passed on the stack.

   Register allocation after the prologue (5 pushes, 40 bytes):
     r10 = w (48(%rsp) after pushes)
     r11 = x (56(%rsp))
     rbx = y (64(%rsp))
     r12 = z (72(%rsp))
     r13 = current A row pointer (advanced by 8*n per row)
     r14 = row index i
     r15 = n & -4   (number of columns handled by 4-wide vector code)
     rax = column index
     xmm0 = alpha, xmm1 = beta (kept live across the whole function)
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

    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* r15 = n & -4 */

    /*------------------------------------------------------------------
      Step 1: A = A + u1*v1^T + u2*v2^T
      For each row i:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    ------------------------------------------------------------------*/
    movq    %rsi, %r13              /* r13 = &A[0][0] */
    xorl    %r14d, %r14d            /* i = 0 */
.Ls1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   /* ymm2 = u1[i] x4 */
    vbroadcastsd (%r8,%r14,8), %ymm3    /* ymm3 = u2[i] x4 */
    xorl    %eax, %eax                  /* j = 0 */
.Ls1_vec:
    cmpq    %r15, %rax
    jae     .Ls1_tail
    vmovupd (%r13,%rax,8), %ymm4        /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm5        /* v1[j..j+3] */
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rax,8), %ymm5         /* v2[j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Ls1_vec
.Ls1_tail:                              /* scalar tail: n & 3 columns */
    cmpq    %rdi, %rax
    jae     .Ls1_next
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5         /* u1[i]*v1[j] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm5         /* u2[i]*v2[j] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Ls1_tail
.Ls1_next:
    leaq    (%r13,%rdi,8), %r13         /* advance to next row of A */
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Ls1_row

    /*------------------------------------------------------------------
      Step 2: x = x + beta * A^T * y   (uses the updated A)
      Row-wise accumulation: for each row r,
        x[c] += (beta*y[r]) * A[r][c]  for all c.
    ------------------------------------------------------------------*/
    movq    %rsi, %r13              /* r13 = &A[0][0] */
    xorl    %r14d, %r14d            /* r = 0 */
.Ls2_row:
    vmulsd  (%rbx,%r14,8), %xmm1, %xmm2 /* xmm2 = beta * y[r] */
    vbroadcastsd %xmm2, %ymm2           /* ymm2 = t x4 */
    xorl    %eax, %eax                  /* c = 0 */
.Ls2_vec:
    cmpq    %r15, %rax
    jae     .Ls2_tail
    vmovupd (%r11,%rax,8), %ymm4        /* x[c..c+3] */
    vmovupd (%r13,%rax,8), %ymm5        /* A[r][c..c+3] */
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls2_vec
.Ls2_tail:
    cmpq    %rdi, %rax
    jae     .Ls2_next
    vmovsd  (%r11,%rax,8), %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Ls2_tail
.Ls2_next:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Ls2_row

    /*------------------------------------------------------------------
      Step 3: x = x + z
    ------------------------------------------------------------------*/
    xorl    %eax, %eax                  /* c = 0 */
.Ls3_vec:
    cmpq    %r15, %rax
    jae     .Ls3_tail
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls3_vec
.Ls3_tail:
    cmpq    %rdi, %rax
    jae     .Ls4_init
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Ls3_tail

    /*------------------------------------------------------------------
      Step 4: w = w + alpha * A * x   (x is now final)
      For each row i:  w[i] += alpha * (dot of A row i with x)
    ------------------------------------------------------------------*/
.Ls4_init:
    movq    %rsi, %r13              /* r13 = &A[0][0] */
    xorl    %r14d, %r14d            /* i = 0 */
.Ls4_row:
    vxorpd  %ymm4, %ymm4, %ymm4         /* vector accumulator = 0 */
    xorl    %eax, %eax                  /* c = 0 */
.Ls4_vec:
    cmpq    %r15, %rax
    jae     .Ls4_reduce
    vmovupd (%r13,%rax,8), %ymm5        /* A[i][c..c+3] */
    vmulpd  (%r11,%rax,8), %ymm5, %ymm5 /* * x[c..c+3] */
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rax
    jmp     .Ls4_vec
.Ls4_reduce:                            /* horizontal sum of ymm4 -> xmm4 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4         /* [a0+a2, a1+a3] */
    vunpckhpd %xmm4, %xmm4, %xmm5       /* [a1+a3, a1+a3] */
    vaddsd  %xmm5, %xmm4, %xmm4         /* low = a0+a1+a2+a3 */
.Ls4_tail:
    cmpq    %rdi, %rax
    jae     .Ls4_store
    vmovsd  (%r13,%rax,8), %xmm5
    vmulsd  (%r11,%rax,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $1, %rax
    jmp     .Ls4_tail
.Ls4_store:
    vmulsd  %xmm0, %xmm4, %xmm5         /* alpha * dot */
    vaddsd  (%r10,%r14,8), %xmm5, %xmm5 /* + w[i] */
    vmovsd  %xmm5, (%r10,%r14,8)
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Ls4_row

    /*------------------------------------------------------------------
      Epilogue
    ------------------------------------------------------------------*/
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
