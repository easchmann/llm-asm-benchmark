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
    movq    $0, %rbx
L_i_tmp:
    cmpq    %r12, %rbx
    jge     L_end_i_tmp

    /* pointer to tmp row i */
    movq    72(%rsp), %rax
    imulq   %r13, %rax
    leaq    (%rax,%rbx,8), %rax
    addq    %rbx, %rbx
    movq    %rbx, %rcx
    movq    8(%rsp), %rdx       /* dummy: save i*? use stack */
    movq    %rax, 112(%rsp)     /* tmp_row = tmp + i*nj */
    subq    %rbx, %rcx          /* n/a: restore */
    imulq   %r13, %rcx
    imulq   $8, %rcx
    addq    72(%rsp), %rcx
    movq    %rcx, 112(%rsp)
    shrq    $1, %rbx            /* rbx = i again */

    /* compute Arow base ptr at offset 120(%rsp) */
    movq    80(%rsp), %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    addq    %rax, 80(%rsp)
    imulq   $8, %rbx
    addq    %rbx, 80(%rsp)
    shrq    $3, %rbx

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
    movq    $0, %rbp
L_k_tmp:
    cmpq    %r14, %rbp
    jge     L_end_k_tmp

    /* a_val = A[i][k] */
    movq    80(%rsp), %rax
    vmovsd  (%rax,%rbp,8), %xmm1

    /* B row k base */
    movq    88(%rsp), %rax
    movq    %rbp, %rcx
    imulq   %r13, %rcx
    leaq    (%rax,%rcx,8), %rdx

    /* pragma no_vector */
    movq    112(%rsp), %rax
    movq    %r13, %rcx
    movq    $0, %rsi
L_j_tmp:
    cmpq    %rcx, %rsi
    jge     L_end_j_tmp

    /* unroll 4 */
    cmpq    $4, %rcx
    jl      L_j_tmp_tail

    vmovsd  (%rdx,%rsi,8), %xmm2
    vmovsd  8(%rdx,%rsi,8), %xmm3
    vmovsd  16(%rdx,%rsi,8), %xmm4
    vmovsd  24(%rdx,%rsi,8), %xmm5

    vmovsd  (%rax,%rsi,8), %xmm6
    vmovsd  8(%rax,%rsi,8), %xmm7
    vmovsd  16(%rax,%rsi,8), %xmm8
    vmovsd  24(%rax,%rsi,8), %xmm9

    vfmadd231sd %xmm1, %xmm2, %xmm6
    vfmadd231sd %xmm1, %xmm3, %xmm7
    vfmadd231sd %xmm1, %xmm4, %xmm8
    vfmadd231sd %xmm1, %xmm5, %xmm9

    vmovsd  %xmm6, (%rax,%rsi,8)
    vmovsd  %xmm7, 8(%rax,%rsi,8)
    vmovsd  %xmm8, 16(%rax,%rsi,8)
    vmovsd  %xmm9, 24(%rax,%rsi,8)

    addq    $4, %rsi
    jmp     L_j_tmp

L_j_tmp_tail:
    cmpq    %rcx, %rsi
    jge     L_end_j_tmp
    vmovsd  (%rdx,%rsi,8), %xmm2
    vmovsd  (%rax,%rsi,8), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%rax,%rsi,8)
    incq    %rsi
    jmp     L_j_tmp_tail

L_end_j_tmp:
    incq    %rbp
    jmp     L_k_tmp

L_end_k_tmp:
    /* multiply by alpha */
    movsd   56(%rsp), %xmm0
    vmovddup %xmm0, %xmm0
    vmovapd %xmm0, %ymm0
    movq    112(%rsp), %rax
    movq    %r13, %rcx
    movq    $0, %rsi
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
    /* reset pointers (they were modified) */
    movq    24(%rsp), %r12      /* ni */
    movq    32(%rsp), %r13      /* nj */
    movq    40(%rsp), %r14      /* nk */
    movq    48(%rsp), %r15      /* nl */
    movq    72(%rsp), %rax
    movq    %rax, 112(%rsp)
    movq    88(%rsp), %rax
    movq    %rax, 120(%rsp)
    movq    96(%rsp), %rax
    movq    %rax, 128(%rsp)
    movq    104(%rsp), %rax
    movq    %rax, 48(%rsp)

    movq    $0, %rbx
L_i_D:
    cmpq    %r12, %rbx
    jge     L_end_i_D

    /* tmp_row base */
    movq    72(%rsp), %rax
    imulq   %r13, %rax
    leaq    (%rax,%rbx,8), %rax
    imulq   %r13, %rax
    addq    72(%rsp), %rax
    /* simpler: */
    movq    %r13, %rcx
    imulq   $8, %rcx
    imulq   %rcx, %rbx
    addq    72(%rsp), %rbx
    movq    %rbx, 112(%rsp)     /* tmp_row */
    movq    48(%rsp), %rbx
    imulq   %rcx, %rbx
    addq    104(%rsp), %rbx
    movq    %rbx, 120(%rsp)     /* D_row */
    shrq    $3, %rcx
    movq    %rcx, 128(%rsp)     /* stride_nj */
    shrq    $3, %rbx
    movq    %r15, %rcx
    movq    $0, %rbp

L_j_D:
    cmpq    %r15, %rbp
    jge     L_end_j_D

    /* D_row[j] *= beta */
    movq    120(%rsp), %rax
    vmovsd  (%rax,%rbp,8), %xmm0
    vmulsd  64(%rsp), %xmm0, %xmm0

    /* sum += tmp[i][k] * C[k][j] */
    vxorpd  %xmm1, %xmm1, %xmm1
    movq    $0, %rcx
    movq    128(%rsp), %rdx     /* stride of C in bytes */
L_kk_D:
    cmpq    %r13, %rcx
    jge     L_end_kk_D

    movq    112(%rsp), %rax
    vmovsd  (%rax,%rcx,8), %xmm2
    /* C[k][j] base = C + k*nl + j */
    movq    96(%rsp), %rax
    imulq   %r15, %rcx
    leaq    (%rax,%rcx,8), %rdx
    shrq    $2, %rcx            /* save: rcx = k*nl/4 */
    movq    %rcx, 8(%rsp)
    vmovsd  (%rdx,%rbp,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm1
    movq    8(%rsp), %rcx
    addq    %r15, %rcx
    incq    %rcx
    /* Fix: rcx should be k+1 */
    movq    8(%rsp), %rcx
    incq    %rcx
    jmp     L_kk_D

L_end_kk_D:
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rbp,8)
    incq    %rbp
    movq    %r15, %rcx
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
