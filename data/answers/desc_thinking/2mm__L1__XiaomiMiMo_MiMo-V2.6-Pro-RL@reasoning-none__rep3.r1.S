    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $136, %rsp

    /* Spill arguments */
    movq    %rdi, 24(%rsp)      /* ni */
    movq    %rsi, 32(%rsp)      /* nj */
    movq    %rdx, 40(%rsp)      /* nk */
    movq    %rcx, 48(%rsp)      /* nl */
    movsd   %xmm0, 56(%rsp)     /* alpha */
    movsd   %xmm1, 64(%rsp)     /* beta */
    movq    %r8,  72(%rsp)      /* tmp */
    movq    %r9,  80(%rsp)      /* A */
    movq    176(%rsp), %rax     /* B */
    movq    %rax, 88(%rsp)
    movq    184(%rsp), %rax     /* C */
    movq    %rax, 96(%rsp)
    movq    192(%rsp), %rax     /* D */
    movq    %rax, 104(%rsp)

    movq    24(%rsp), %r12      /* ni */
    movq    32(%rsp), %r13      /* nj */
    movq    40(%rsp), %r14      /* nk */
    movq    48(%rsp), %r15      /* nl */

    /* ================== tmp = alpha * A * B ================== */
    xorq    %rbx, %rbx
L_i_tmp:
    cmpq    %r12, %rbx
    jge     L_end_i_tmp

    /* tmp_row = tmp + i*nj*8 */
    movq    %rbx, %rax
    imulq   %r13, %rax
    imulq   $8, %rax
    addq    72(%rsp), %rax
    movq    %rax, 112(%rsp)     /* tmp_row */

    /* Arow = A + i*nk*8 */
    movq    %rbx, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    addq    80(%rsp), %rax
    movq    %rax, 120(%rsp)     /* Arow */

    /* zero tmp row */
    movq    112(%rsp), %rax
    movq    %r13, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
L_zero_tmp:
    cmpq    $4, %rcx
    jl      L_zero_tmp_tail
    vmovapd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     L_zero_tmp
L_zero_tmp_tail:
    testq   %rcx, %rcx
    jz      L_zero_tmp_done
    vmovsd  %xmm0, (%rax)
    decq    %rcx
    testq   %rcx, %rcx
    jz      L_zero_tmp_done
    vmovsd  %xmm0, 8(%rax)
    decq    %rcx
    testq   %rcx, %rcx
    jz      L_zero_tmp_done
    vmovsd  %xmm0, 16(%rax)
L_zero_tmp_done:

    /* k loop */
    xorq    %rbp, %rbp
L_k_tmp:
    cmpq    %r14, %rbp
    jge     L_end_k_tmp

    /* a_val = A[i][k] */
    movq    120(%rsp), %rax
    vmovsd  (%rax,%rbp,8), %xmm1

    /* B row k base */
    movq    %rbp, %rax
    imulq   %r13, %rax
    imulq   $8, %rax
    addq    88(%rsp), %rax
    movq    %rax, 128(%rsp)     /* Brow */

    movq    112(%rsp), %rax     /* tmp_row */
    movq    %r13, %rcx
    xorq    %rsi, %rsi
L_j_tmp:
    cmpq    %rcx, %rsi
    jge     L_end_j_tmp

    cmpq    $4, %rcx
    jl      L_j_tmp_tail

    /* unroll 4 */
    movq    128(%rsp), %rdx
    vmovsd  (%rdx,%rsi,8), %xmm2
    vmovsd  8(%rdx,%rsi,8), %xmm3
    vmovsd  16(%rdx,%rsi,8), %xmm4
    vmovsd  24(%rdx,%rsi,8), %xmm5

    vmovsd  (%rax,%rsi,8), %xmm6
    vmovsd  8(%rax,%rsi,8), %xmm7
    vmovsd  16(%rax,%rsi,8), %xmm8
    vmovsd  24(%rax,%rsi,8), %xmm9

    vfmadd231sd %xmm2, %xmm1, %xmm6
    vfmadd231sd %xmm3, %xmm1, %xmm7
    vfmadd231sd %xmm4, %xmm1, %xmm8
    vfmadd231sd %xmm5, %xmm1, %xmm9

    vmovsd  %xmm6, (%rax,%rsi,8)
    vmovsd  %xmm7, 8(%rax,%rsi,8)
    vmovsd  %xmm8, 16(%rax,%rsi,8)
    vmovsd  %xmm9, 24(%rax,%rsi,8)

    addq    $4, %rsi
    jmp     L_j_tmp

L_j_tmp_tail:
    cmpq    %rcx, %rsi
    jge     L_end_j_tmp
    movq    128(%rsp), %rdx
    vmovsd  (%rdx,%rsi,8), %xmm2
    vmovsd  (%rax,%rsi,8), %xmm3
    vfmadd231sd %xmm2, %xmm1, %xmm3
    vmovsd  %xmm3, (%rax,%rsi,8)
    incq    %rsi
    jmp     L_j_tmp_tail

L_end_j_tmp:
    incq    %rbp
    jmp     L_k_tmp

L_end_k_tmp:
    /* multiply by alpha */
    movsd   56(%rsp), %xmm0
    movq    112(%rsp), %rax
    movq    %r13, %rcx
    xorq    %rsi, %rsi
L_scale_tmp:
    cmpq    $4, %rcx
    jl      L_scale_tmp_tail
    vmovsd  (%rax,%rsi,8), %xmm1
    vmovsd  8(%rax,%rsi,8), %xmm2
    vmovsd  16(%rax,%rsi,8), %xmm3
    vmovsd  24(%rax,%rsi,8), %xmm4
    vmulsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm1, (%rax,%rsi,8)
    vmovsd  %xmm2, 8(%rax,%rsi,8)
    vmovsd  %xmm3, 16(%rax,%rsi,8)
    vmovsd  %xmm4, 24(%rax,%rsi,8)
    addq    $4, %rsi
    jmp     L_scale_tmp
L_scale_tmp_tail:
    cmpq    %rcx, %rsi
    jge     L_scale_tmp_done
    vmovsd  (%rax,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%rsi,8)
    incq    %rsi
    jmp     L_scale_tmp_tail
L_scale_tmp_done:

    incq    %rbx
    jmp     L_i_tmp

L_end_i_tmp:

    /* ================== D = beta*D + tmp*C ================== */
    xorq    %rbx, %rbx
L_i_D:
    cmpq    %r12, %rbx
    jge     L_end_i_D

    /* tmp_row = tmp + i*nj*8 */
    movq    %rbx, %rax
    imulq   %r13, %rax
    imulq   $8, %rax
    addq    72(%rsp), %rax
    movq    %rax, 112(%rsp)     /* tmp_row */

    /* D_row = D + i*nl*8 */
    movq    %rbx, %rax
    imulq   %r15, %rax
    imulq   $8, %rax
    addq    104(%rsp), %rax
    movq    %rax, 120(%rsp)     /* D_row */

    /* j loop */
    xorq    %rbp, %rbp
L_j_D:
    cmpq    %r15, %rbp
    jge     L_end_j_D

    /* acc = beta * D[i][j] */
    movq    120(%rsp), %rax
    vmovsd  (%rax,%rbp,8), %xmm0
    vmulsd  64(%rsp), %xmm0, %xmm0

    /* sum += tmp[i][k] * C[k][j] */
    vxorpd  %xmm1, %xmm1, %xmm1
    xorq    %rcx, %rcx
L_kk_D:
    cmpq    %r13, %rcx
    jge     L_end_kk_D

    /* t = tmp[i][k] */
    movq    112(%rsp), %rax
    vmovsd  (%rax,%rcx,8), %xmm2

    /* C[k][j] = C + (k*nl + j)*8 */
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rbp, %rax
    imulq   $8, %rax
    addq    96(%rsp), %rax
    vmovsd  (%rax), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm1

    incq    %rcx
    jmp     L_kk_D

L_end_kk_D:
    vaddsd  %xmm1, %xmm0, %xmm0
    movq    120(%rsp), %rax
    vmovsd  %xmm0, (%rax,%rbp,8)
    incq    %rbp
    jmp     L_j_D

L_end_j_D:
    incq    %rbx
    jmp     L_i_D

L_end_i_D:

    addq    $136, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
