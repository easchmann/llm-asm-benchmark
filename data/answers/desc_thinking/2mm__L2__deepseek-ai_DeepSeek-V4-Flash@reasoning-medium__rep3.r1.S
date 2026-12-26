/* mm2: D = alpha*A*B*C + beta*D
   AT&T syntax, x86-64, System V calling convention.
   Uses only SSE2 scalar instructions.
   No external calls.
*/

    .text
    .globl mm2
    .type mm2, @function

mm2:
    /* Save rbp and set frame pointer */
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $128, %rsp          /* Allocate local storage */

    /* Store parameters */
    movq    %rdi, -8(%rbp)      /* ni */
    movq    %rsi, -16(%rbp)     /* nj */
    movq    %rdx, -24(%rbp)     /* nk */
    movq    %rcx, -32(%rbp)     /* nl */
    movsd   %xmm0, -40(%rbp)    /* alpha */
    movsd   %xmm1, -48(%rbp)    /* beta */
    movq    %r8,  -56(%rbp)     /* tmp */
    movq    %r9,  -64(%rbp)     /* A */
    movq    16(%rbp), %rax
    movq    %rax, -72(%rbp)     /* B */
    movq    24(%rbp), %rax
    movq    %rax, -80(%rbp)     /* C */
    movq    32(%rbp), %rax
    movq    %rax, -88(%rbp)     /* D */

    /* ------------------------------------------------------------
       Initialize tmp to 0
       ------------------------------------------------------------ */
    movq    -56(%rbp), %rdi     /* tmp */
    movq    -8(%rbp), %rax
    imulq   -16(%rbp), %rax     /* ni * nj */
    movq    %rax, %rcx
    xorps   %xmm0, %xmm0
    testq   %rcx, %rcx
    jz      .Lzero_done
.Lzero_loop:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lzero_loop
.Lzero_done:

    /* ------------------------------------------------------------
       First multiplication: tmp = alpha * A * B
       for i in [0,ni):
         for k in [0,nk):
           a = alpha * A[i][k]
           for j in [0,nj):
             tmp[i][j] += a * B[k][j]
       ------------------------------------------------------------ */
    xorq    %r10, %r10          /* i = 0 */
.Li_loop_tmp:
    /* tmp_row = tmp + i*nj */
    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    movq    -56(%rbp), %r9
    leaq    (%r9,%rax,8), %r9   /* r9 = tmp_row */

    /* a_row = A + i*nk */
    movq    %r10, %rax
    imulq   -24(%rbp), %rax
    movq    -64(%rbp), %rcx
    leaq    (%rcx,%rax,8), %rcx /* rcx = a_row */

    xorq    %r11, %r11          /* k = 0 */
.Lk_loop_tmp:
    /* a = alpha * A[i][k] */
    movsd   (%rcx,%r11,8), %xmm0
    mulsd   -40(%rbp), %xmm0

    /* b_row = B + k*nj */
    movq    %r11, %rax
    imulq   -16(%rbp), %rax
    movq    -72(%rbp), %rdx
    leaq    (%rdx,%rax,8), %rdx /* rdx = b_row */

    xorq    %r8, %r8            /* j = 0 */
.Lj_loop_tmp:
    movsd   (%r9,%r8,8), %xmm1  /* tmp_row[j] */
    movsd   (%rdx,%r8,8), %xmm2  /* b_row[j] */
    mulsd   %xmm0, %xmm2        /* a * b */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9,%r8,8)
    incq    %r8
    cmpq    -16(%rbp), %r8
    jl      .Lj_loop_tmp

    incq    %r11
    cmpq    -24(%rbp), %r11
    jl      .Lk_loop_tmp

    incq    %r10
    cmpq    -8(%rbp), %r10
    jl      .Li_loop_tmp

    /* ------------------------------------------------------------
       Second multiplication: D = beta*D + tmp * C
       for i in [0,ni):
         D[i][l] *= beta for all l
         for j in [0,nj):
           a = tmp[i][j]
           for l in [0,nl):
             D[i][l] += a * C[j][l]
       ------------------------------------------------------------ */
    xorq    %r10, %r10          /* i = 0 */
.Li_loop_d:
    /* d_row = D + i*nl */
    movq    %r10, %rax
    imulq   -32(%rbp), %rax
    movq    -88(%rbp), %r9
    leaq    (%r9,%rax,8), %r9   /* r9 = d_row */

    /* Scale D[i][l] by beta */
    movsd   -48(%rbp), %xmm0    /* beta */
    xorq    %r8, %r8            /* l = 0 */
.Ld_scale_loop:
    movsd   (%r9,%r8,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9,%r8,8)
    incq    %r8
    cmpq    -32(%rbp), %r8
    jl      .Ld_scale_loop

    /* tmp_row = tmp + i*nj */
    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    movq    -56(%rbp), %rcx
    leaq    (%rcx,%rax,8), %rcx /* rcx = tmp_row */

    xorq    %r11, %r11          /* j = 0 */
.Lj_loop_d:
    /* a = tmp[i][j] */
    movsd   (%rcx,%r11,8), %xmm0

    /* c_row = C + j*nl */
    movq    %r11, %rax
    imulq   -32(%rbp), %rax
    movq    -80(%rbp), %rdx
    leaq    (%rdx,%rax,8), %rdx /* rdx = c_row */

    xorq    %r8, %r8            /* l = 0 */
.Ll_loop_d:
    movsd   (%r9,%r8,8), %xmm1  /* d_row[l] */
    movsd   (%rdx,%r8,8), %xmm2  /* c_row[l] */
    mulsd   %xmm0, %xmm2        /* a * c */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9,%r8,8)
    incq    %r8
    cmpq    -32(%rbp), %r8
    jl      .Ll_loop_d

    incq    %r11
    cmpq    -16(%rbp), %r11
    jl      .Lj_loop_d

    incq    %r10
    cmpq    -8(%rbp), %r10
    jl      .Li_loop_d

    /* Restore rbp and return */
    addq    $128, %rsp
    popq    %rbp
    ret

.size mm2, .-mm2
