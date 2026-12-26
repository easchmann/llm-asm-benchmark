/* mm2: D = alpha*A*B*C + beta*D
   Uses AT&T syntax, x86-64, System V calling convention.
   No external calls, uses SSE2 only (scalar double).
*/

    .text
    .globl mm2
    .type mm2, @function

mm2:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp   /* Allocate space for locals */

    /* Store arguments */
    movq    %rdi, -64(%rbp)   /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* nl */
    movsd   %xmm0, -8(%rbp)   /* alpha */
    movsd   %xmm1, -16(%rbp)  /* beta */
    movq    %r8,  -24(%rbp)   /* tmp */
    movq    %r9,  -32(%rbp)   /* A */
    movq    16(%rbp), %rax
    movq    %rax, -40(%rbp)   /* B */
    movq    24(%rbp), %rax
    movq    %rax, -48(%rbp)   /* C */
    movq    32(%rbp), %rax
    movq    %rax, -56(%rbp)   /* D */

    /* ------------------------------------------------------------
       Initialize tmp to 0
       ------------------------------------------------------------ */
    movq    -64(%rbp), %rax    /* ni */
    imulq   %r13, %rax         /* ni*nj */
    movq    %rax, %rcx         /* count = ni*nj */
    movq    -24(%rbp), %rdi    /* tmp */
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
    xorq    %r12, %r12          /* i = 0 */
.Li_loop_tmp:
    /* t_row = tmp + i*nj */
    movq    -24(%rbp), %rax
    movq    %r13, %rdx
    imulq   %r12, %rdx          /* i*nj */
    leaq    (%rax,%rdx,8), %r8  /* t_row */

    /* a_row = A + i*nk */
    movq    -32(%rbp), %rax
    movq    %r14, %rdx
    imulq   %r12, %rdx          /* i*nk */
    leaq    (%rax,%rdx,8), %r9  /* a_row */

    xorq    %rbx, %rbx          /* k = 0 */
.Lk_loop_tmp:
    /* a = alpha * A[i][k] */
    movsd   (%r9,%rbx,8), %xmm0
    mulsd   -8(%rbp), %xmm0

    /* b_row = B + k*nj */
    movq    -40(%rbp), %rax
    movq    %r13, %rdx
    imulq   %rbx, %rdx          /* k*nj */
    leaq    (%rax,%rdx,8), %r10 /* b_row */

    xorq    %rcx, %rcx          /* j = 0 */
.Lj_loop_tmp:
    movsd   (%r8,%rcx,8), %xmm1 /* t_row[j] */
    movsd   (%r10,%rcx,8), %xmm2 /* b_row[j] */
    mulsd   %xmm0, %xmm2        /* a * b */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r8,%rcx,8)
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lj_loop_tmp

    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lk_loop_tmp

    incq    %r12
    cmpq    -64(%rbp), %r12
    jl      .Li_loop_tmp

    /* ------------------------------------------------------------
       Second multiplication: D = beta*D + tmp * C
       for i in [0,ni):
         for l in [0,nl):
           D[i][l] *= beta
         for j in [0,nj):
           a = tmp[i][j]
           for l in [0,nl):
             D[i][l] += a * C[j][l]
       ------------------------------------------------------------ */
    movq    -56(%rbp), %r10     /* D */
    movq    -24(%rbp), %r8      /* tmp */
    movq    -48(%rbp), %r9      /* C */

    xorq    %r12, %r12          /* i = 0 */
.Li_loop_d:
    /* d_row = D + i*nl */
    movq    %r15, %rax
    imulq   %r12, %rax          /* i*nl */
    leaq    (%r10,%rax,8), %r11 /* d_row */

    /* scale D[i][l] by beta */
    movsd   -16(%rbp), %xmm0    /* beta */
    xorq    %rcx, %rcx          /* l = 0 */
.Ld_scale_loop:
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rcx,8)
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Ld_scale_loop

    /* tmp_row = tmp + i*nj */
    movq    %r13, %rax
    imulq   %r12, %rax          /* i*nj */
    leaq    (%r8,%rax,8), %rsi  /* tmp_row */

    xorq    %rbx, %rbx          /* j = 0 */
.Lj_loop_d:
    /* a = tmp[i][j] */
    movsd   (%rsi,%rbx,8), %xmm0   /* a */

    /* c_row = C + j*nl */
    movq    %r15, %rax
    imulq   %rbx, %rax           /* j*nl */
    leaq    (%r9,%rax,8), %rdi   /* c_row */

    xorq    %rcx, %rcx           /* l = 0 */
.Ll_loop_d:
    movsd   (%r11,%rcx,8), %xmm1 /* d_row[l] */
    movsd   (%rdi,%rcx,8), %xmm2 /* c_row[l] */
    mulsd   %xmm0, %xmm2         /* a * c */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r11,%rcx,8)
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Ll_loop_d

    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lj_loop_d

    incq    %r12
    cmpq    -64(%rbp), %r12
    jl      .Li_loop_d

    /* Restore callee-saved registers and return */
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
