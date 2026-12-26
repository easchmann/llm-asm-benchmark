/* mm2: D = beta*D + alpha * ((A*B)*C)
   ni, nj, nk, nl are long; A ni×nk, B nk×nj, C nj×nl, D ni×nl, tmp ni×nj
   All matrices row-major, double precision.
   GNU assembler, AT&T syntax, x86-64, System V ABI.
   Uses AVX2 (YMM registers) and FMA3.
*/
    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    /* prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to stack */
    movq    %rdi, -8(%rbp)      /* ni */
    movq    %rsi, -16(%rbp)     /* nj */
    movq    %rdx, -24(%rbp)     /* nk */
    movq    %rcx, -32(%rbp)     /* nl */
    movsd   %xmm0, -40(%rbp)    /* alpha */
    movsd   %xmm1, -48(%rbp)    /* beta */

    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)     /* tmp */
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)     /* A */
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)     /* B */
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)     /* C */
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)     /* D */

    /* Load dimensions into callee-saved registers */
    movq    -8(%rbp), %r12      /* ni */
    movq    -16(%rbp), %r13     /* nj */
    movq    -24(%rbp), %r14     /* nk */
    movq    -32(%rbp), %r15     /* nl */

    /* ===================== tmp = A * B ===================== */
    xorq    %r8, %r8            /* i = 0 */
.L_i_loop1:
    cmpq    %r12, %r8
    jge     .L_done_i_loop1

    /* Zero the entire row i of tmp */
    movq    -56(%rbp), %rdx     /* tmp */
    movq    %r8, %rax
    imulq   %r13, %rax          /* i * nj */
    leaq    (%rdx,%rax,8), %r9  /* &tmp[i][0] */
    xorq    %r10, %r10          /* j = 0 */
    xorps   %xmm0, %xmm0        /* 0.0 */
.L_zero_tmp_row:
    cmpq    %r13, %r10
    jge     .L_zero_done
    movsd   %xmm0, (%r9,%r10,8)
    incq    %r10
    jmp     .L_zero_tmp_row
.L_zero_done:

    /* k loop */
    xorq    %r11, %r11          /* k = 0 */
.L_k_loop1:
    cmpq    %r14, %r11
    jge     .L_done_k_loop1

    /* load A[i][k] into xmm1 */
    movq    -64(%rbp), %rax     /* A */
    movq    %r8, %rcx
    imulq   %r14, %rcx          /* i * nk */
    addq    %r11, %rcx          /* i*nk + k */
    movsd   (%rax,%rcx,8), %xmm1

    /* B pointer and row start */
    movq    -72(%rbp), %rbx     /* B */

    /* j loop, vectorised 4 at a time using YMM */
    xorq    %r10, %r10          /* j = 0 */
.L_j_block_loop1:
    movq    %r13, %rax
    subq    %r10, %rax
    cmpq    $4, %rax
    jl      .L_j_scalar_loop1

    /* load B[k][j..j+3] */
    movq    %r11, %rdx
    imulq   %r13, %rdx          /* k * nj */
    addq    %r10, %rdx          /* k*nj + j */
    vmovupd (%rbx,%rdx,8), %ymm2

    /* broadcast A[i][k] */
    vbroadcastsd %xmm1, %ymm1

    /* current tmp[i][j..j+3] */
    vmovupd (%r9,%r10,8), %ymm3

    /* tmp += a * B */
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r9,%r10,8)

    addq    $4, %r10
    jmp     .L_j_block_loop1

    /* scalar tail for j (0-3 remaining) */
.L_j_scalar_loop1:
    movq    %r11, %rdx
    imulq   %r13, %rdx          /* k * nj */
    cmpq    %r13, %r10
    jge     .L_j_done_loop1
.L_j_scalar1:
    /* tmp[i][j] += a * B[k][j] */
    movsd   (%r9,%r10,8), %xmm3
    movq    %rdx, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9,%r10,8)
    incq    %r10
    cmpq    %r13, %r10
    jl      .L_j_scalar1
.L_j_done_loop1:

    incq    %r11
    jmp     .L_k_loop1
.L_done_k_loop1:
    incq    %r8
    jmp     .L_i_loop1
.L_done_i_loop1:

    /* ===================== D = beta*D + alpha * (tmp * C) ===================== */

    xorq    %r8, %r8            /* i = 0 */
.L_i_loop2:
    cmpq    %r12, %r8
    jge     .L_done_i_loop2

    /* block loop over l (4 columns at a time) */
    xorq    %r9, %r9            /* l = 0 */
.L_l_block_loop2:
    movq    %r15, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      .L_l_scalar_loop2

    /* clear accumulator for this l-block */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* j loop over all nj */
    xorq    %r10, %r10          /* j = 0 */
.L_j_loop2:
    cmpq    %r13, %r10
    jge     .L_j_done_loop2

    /* broadcast tmp[i][j] */
    movq    -56(%rbp), %rax
    movq    %r8, %rcx
    imulq   %r13, %rcx          /* i*nj */
    addq    %r10, %rcx          /* i*nj + j */
    vbroadcastsd (%rax,%rcx,8), %ymm1

    /* load C[j][l..l+3] */
    movq    -80(%rbp), %rbx     /* C */
    movq    %r10, %rdx
    imulq   %r15, %rdx          /* j*nl */
    addq    %r9, %rdx           /* j*nl + l */
    vmovupd (%rbx,%rdx,8), %ymm2

    /* acc += tmp[i][j] * C[j][l..l+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %r10
    jmp     .L_j_loop2
.L_j_done_loop2:

    /* update D[i][l..l+3] = beta * D[i][l..l+3] + alpha * acc */
    movq    -88(%rbp), %rax
    movq    %r8, %rcx
    imulq   %r15, %rcx          /* i*nl */
    addq    %r9, %rcx           /* i*nl + l */
    vmovupd (%rax,%rcx,8), %ymm1   /* old D */

    vbroadcastsd -48(%rbp), %ymm2  /* beta */
    vmulpd  %ymm2, %ymm1, %ymm1    /* beta * old D */

    vbroadcastsd -40(%rbp), %ymm3  /* alpha */
    vmulpd  %ymm3, %ymm0, %ymm0    /* alpha * acc */

    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%rcx,8)

    addq    $4, %r9
    jmp     .L_l_block_loop2

    /* scalar tail for l (0-3 remaining) */
.L_l_scalar_loop2:
    cmpq    %r15, %r9
    jge     .L_done_l_loop2
.L_l_scalar2:
    /* scalar sum over j */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10          /* j = 0 */
.L_j_scalar2:
    cmpq    %r13, %r10
    jge     .L_j_scalar_done2
    /* sum += tmp[i][j] * C[j][l] */
    movq    -56(%rbp), %rax
    movq    %r8, %rcx
    imulq   %r13, %rcx
    addq    %r10, %rcx
    movsd   (%rax,%rcx,8), %xmm1
    movq    -80(%rbp), %rbx
    movq    %r10, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    movsd   (%rbx,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r10
    jmp     .L_j_scalar2
.L_j_scalar_done2:
    /* D[i][l] = beta*D[i][l] + alpha*sum */
    movq    -88(%rbp), %rax
    movq    %r8, %rcx
    imulq   %r15, %rcx
    addq    %r9, %rcx
    movsd   (%rax,%rcx,8), %xmm1   /* old D */
    mulsd   -48(%rbp), %xmm1       /* beta * old */
    movsd   -40(%rbp), %xmm2       /* alpha */
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rax,%rcx,8)

    incq    %r9
    cmpq    %r15, %r9
    jl      .L_l_scalar2
.L_done_l_loop2:
    incq    %r8
    jmp     .L_i_loop2
.L_done_i_loop2:

    /* epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
