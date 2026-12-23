/* x86-64 AVX2 implementation of mm3 */

.globl mm3
.type mm3, @function
mm3:
    /* ---------- Prologue ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save size arguments in callee-saved registers */
    movq    %rdi, %r12        /* ni  */
    movq    %rsi, %r13        /* nj  */
    movq    %rdx, %r14        /* nk  */
    movq    %rcx, %r15        /* nl  */
    movq    %r8,  %rbx        /* nm  */
    /* %r9 = E (already in place) */

    /* Save base_E (in %r9) to stack slot -24(%rsp) for later use in phase 5 */
    movq    %r9, -24(%rsp)

    /* Stack layout after pushes (relative to %rsp):
     *   0   : saved r15
     *   8   : saved r14
     *  16   : saved r13
     *  24   : saved r12
     *  32   : saved rbp
     *  40   : saved rbx
     *  48   : return address
     *  56   : A
     *  64   : B
     *  72   : F
     *  80   : C
     *  88   : D
     *  96   : G
     */

    /* ================================================================
     * Phase 0: Zero E (ni x nj)
     * ================================================================ */
    vxorpd  %ymm0, %ymm0, %ymm0          /* zero vector */
    movq    %r9, %r8                     /* row_E = base_E */
    movq    %r13, %rsi                   /* stride_E = nj * 8 */
    salq    $3, %rsi
    movq    %r13, %rdx
    andq    $-4, %rdx                    /* nj_rounded = nj & -4 */
    xorq    %rax, %rax                   /* i = 0 */

.Lzero_E_i:
    xorq    %rcx, %rcx                   /* j = 0 */
    cmpq    %rdx, %rcx
    jge     .Lzero_E_scalar
.Lzero_E_vec:
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .Lzero_E_vec
.Lzero_E_scalar:
    cmpq    %r13, %rcx
    jge     .Lzero_E_next_i
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Lzero_E_scalar
.Lzero_E_next_i:
    addq    %rsi, %r8                    /* row_E += stride_E */
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lzero_E_i

    /* ================================================================
     * Phase 1: E = A * B   (ni x nk) * (nk x nj)
     * ================================================================ */
    movq    56(%rsp), %r10               /* base_A -> save in red zone */
    movq    %r10, -8(%rsp)
    movq    64(%rsp), %r11               /* base_B */
    /* base_E already in %r9 */
    movq    -8(%rsp), %r8                /* row_A = base_A */
    movq    %r9, %rdi                    /* row_E = base_E */
    movq    %r14, %rbp
    salq    $3, %rbp                     /* stride_A = nk * 8 */
    movq    %r13, %rdx
    andq    $-4, %rdx
    movq    %rdx, -16(%rsp)              /* save nj_rounded */
    xorq    %rax, %rax                   /* i = 0 */

.LmulAB_i:
    movq    %r11, %r10                   /* row_B = base_B */
    xorq    %rcx, %rcx                   /* k = 0 */
.LmulAB_k:
    vbroadcastsd (%r8,%rcx,8), %ymm0     /* broadcast A[i,k] */
    movq    -16(%rsp), %rsi              /* nj_rounded */
    xorq    %rdx, %rdx                   /* j = 0 */
    cmpq    %rsi, %rdx
    jge     .LmulAB_j_scalar
.LmulAB_j_vec:
    vmovupd (%r10,%rdx,8), %ymm1         /* load B[k,j:j+3] */
    vmovupd (%rdi,%rdx,8), %ymm2         /* load E[i,j:j+3] */
    vfmadd231pd %ymm0, %ymm1, %ymm2      /* ymm2 += ymm0 * ymm1 */
    vmovupd %ymm2, (%rdi,%rdx,8)         /* store E[i,j:j+3] */
    addq    $4, %rdx
    cmpq    %rsi, %rdx
    jl      .LmulAB_j_vec
.LmulAB_j_scalar:
    cmpq    %r13, %rdx
    jge     .LmulAB_k_next
    vmovsd  (%r10,%rdx,8), %xmm1         /* load B[k,j] */
    vmovsd  (%rdi,%rdx,8), %xmm2         /* load E[i,j] */
    vmulsd  %xmm0, %xmm1, %xmm1          /* xmm1 = a * b */
    vaddsd  %xmm1, %xmm2, %xmm2          /* xmm2 += a*b */
    vmovsd  %xmm2, (%rdi,%rdx,8)         /* store E[i,j] */
    incq    %rdx
    jmp     .LmulAB_j_scalar
.LmulAB_k_next:
    /* row_B += stride_E (nj*8) */
    movq    %r13, %rsi
    salq    $3, %rsi
    addq    %rsi, %r10
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .LmulAB_k
    /* row_A += stride_A, row_E += stride_E */
    addq    %rbp, %r8
    movq    %r13, %rsi
    salq    $3, %rsi
    addq    %rsi, %rdi
    incq    %rax
    cmpq    %r12, %rax
    jl      .LmulAB_i

    /* ================================================================
     * Phase 2: Zero F (nj x nl)
     * ================================================================ */
    movq    72(%rsp), %r8                /* base_F -> row_F */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rsi                   /* stride_F = nl * 8 */
    salq    $3, %rsi
    movq    %r15, %rdx
    andq    $-4, %rdx                    /* nl_rounded */
    xorq    %rax, %rax                   /* j = 0 */
.Lzero_F_j:
    xorq    %rcx, %rcx                   /* l = 0 */
    cmpq    %rdx, %rcx
    jge     .Lzero_F_scalar
.Lzero_F_vec:
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .Lzero_F_vec
.Lzero_F_scalar:
    cmpq    %r15, %rcx
    jge     .Lzero_F_next_j
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Lzero_F_scalar
.Lzero_F_next_j:
    addq    %rsi, %r8                    /* row_F += stride_F */
    incq    %rax
    cmpq    %r13, %rax
    jl      .Lzero_F_j

    /* ================================================================
     * Phase 3: F = C * D   (nj x nm) * (nm x nl)
     * ================================================================ */
    movq    80(%rsp), %r10               /* base_C -> save in red zone */
    movq    %r10, -8(%rsp)
    movq    88(%rsp), %r11               /* base_D */
    movq    72(%rsp), %r9                /* base_F (overwrites %r9, but base_E saved at -24(%rsp)) */
    movq    -8(%rsp), %r8                /* row_C = base_C */
    movq    %r9, %rdi                    /* row_F = base_F */
    movq    %rbx, %rbp
    salq    $3, %rbp                     /* stride_C = nm * 8 */
    movq    %r15, %rdx
    andq    $-4, %rdx
    movq    %rdx, -16(%rsp)              /* save nl_rounded */
    xorq    %rax, %rax                   /* j = 0 */

.LmulCD_j:
    movq    %r11, %r10                   /* row_D = base_D */
    xorq    %rcx, %rcx                   /* m = 0 */
.LmulCD_m:
    vbroadcastsd (%r8,%rcx,8), %ymm0     /* broadcast C[j,m] */
    movq    -16(%rsp), %rsi              /* nl_rounded */
    xorq    %rdx, %rdx                   /* l = 0 */
    cmpq    %rsi, %rdx
    jge     .LmulCD_l_scalar
.LmulCD_l_vec:
    vmovupd (%r10,%rdx,8), %ymm1         /* load D[m,l:l+3] */
    vmovupd (%rdi,%rdx,8), %ymm2         /* load F[j,l:l+3] */
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rdi,%rdx,8)
    addq    $4, %rdx
    cmpq    %rsi, %rdx
    jl      .LmulCD_l_vec
.LmulCD_l_scalar:
    cmpq    %r15, %rdx
    jge     .LmulCD_m_next
    vmovsd  (%r10,%rdx,8), %xmm1
    vmovsd  (%rdi,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .LmulCD_l_scalar
.LmulCD_m_next:
    /* row_D += stride_F (nl*8) */
    movq    %r15, %rsi
    salq    $3, %rsi
    addq    %rsi, %r10
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .LmulCD_m
    /* row_C += stride_C, row_F += stride_F */
    addq    %rbp, %r8
    movq    %r15, %rsi
    salq    $3, %rsi
    addq    %rsi, %rdi
    incq    %rax
    cmpq    %r13, %rax
    jl      .LmulCD_j

    /* ================================================================
     * Phase 4: Zero G (ni x nl)
     * ================================================================ */
    movq    96(%rsp), %r8                /* base_G -> row_G */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rsi                   /* stride_G = nl * 8 */
    salq    $3, %rsi
    movq    %r15, %rdx
    andq    $-4, %rdx                    /* nl_rounded */
    xorq    %rax, %rax                   /* i = 0 */
.Lzero_G_i:
    xorq    %rcx, %rcx                   /* l = 0 */
    cmpq    %rdx, %rcx
    jge     .Lzero_G_scalar
.Lzero_G_vec:
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .Lzero_G_vec
.Lzero_G_scalar:
    cmpq    %r15, %rcx
    jge     .Lzero_G_next_i
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Lzero_G_scalar
.Lzero_G_next_i:
    addq    %rsi, %r8                    /* row_G += stride_G */
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lzero_G_i

    /* ================================================================
     * Phase 5: G = E * F   (ni x nj) * (nj x nl)
     * ================================================================ */
    /* Restore base_E from stack */
    movq    -24(%rsp), %r9               /* base_E */
    movq    72(%rsp), %r10               /* base_F */
    movq    96(%rsp), %rdi               /* base_G -> row_G */
    movq    %r9, %r8                     /* base_E -> row_E */
    /* stride_E = nj*8, stride_G = nl*8, nl_rounded = nl & -4 */
    movq    %r15, %rdx
    andq    $-4, %rdx
    movq    %rdx, -8(%rsp)               /* save nl_rounded */
    movq    %r15, %rbp
    salq    $3, %rbp                     /* stride_G = nl*8 in %rbp */
    xorq    %rax, %rax                   /* i = 0 */

.LmulEF_i:
    movq    %r10, %r11                   /* row_F = base_F */
    xorq    %rcx, %rcx                   /* j = 0 */
.LmulEF_j:
    vbroadcastsd (%r8,%rcx,8), %ymm0     /* broadcast E[i,j] */
    movq    -8(%rsp), %rsi               /* nl_rounded */
    xorq    %rdx, %rdx                   /* l = 0 */
    cmpq    %rsi, %rdx
    jge     .LmulEF_l_scalar
.LmulEF_l_vec:
    vmovupd (%r11,%rdx,8), %ymm1         /* load F[j,l:l+3] */
    vmovupd (%rdi,%rdx,8), %ymm2         /* load G[i,l:l+3] */
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rdi,%rdx,8)
    addq    $4, %rdx
    cmpq    %rsi, %rdx
    jl      .LmulEF_l_vec
.LmulEF_l_scalar:
    cmpq    %r15, %rdx
    jge     .LmulEF_j_next
    vmovsd  (%r11,%rdx,8), %xmm1
    vmovsd  (%rdi,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .LmulEF_l_scalar
.LmulEF_j_next:
    addq    %rbp, %r11                   /* row_F += stride_G */
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .LmulEF_j
    /* row_E += stride_E (nj*8), row_G += stride_G (nl*8) */
    movq    %r13, %rsi
    salq    $3, %rsi
    addq    %rsi, %r8
    addq    %rbp, %rdi
    incq    %rax
    cmpq    %r12, %rax
    jl      .LmulEF_i

    /* ---------- Epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
