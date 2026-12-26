.section .text
.globl mm3
.type mm3, @function
mm3:
    /* ------------------------------------------------------------
     * Prologue: save callee‑saved registers and stash arguments
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Callee‑saved registers now hold problem sizes and E base */
    movq    %rdi, %rbx        /* ni  */
    movq    %rsi, %rbp        /* nj  */
    movq    %rdx, %r12        /* nk  */
    movq    %rcx, %r13        /* nl  */
    movq    %r8,  %r14        /* nm  */
    movq    %r9,  %r15        /* E   (base pointer) */

    /* ------------------------------------------------------------
     * Kernel 1:  E = A * B      (ni×nk  ×  nk×nj  →  ni×nj)
     * ---------------------------------------------------------- */
    /* ---- Zero E (ni * nj elements) ---- */
    movq    %r15, %rax                /* ptr = E_base               */
    movq    %rbx, %r10
    imulq   %rbp, %r10                /* r10 = ni * nj              */
    movq    %r10, %r11
    shrq    $2, %r11                  /* vec_count = total / 4      */
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r11, %r11
    jz      .L_k1_zero_sca
.L_k1_zero_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r11
    jnz     .L_k1_zero_vec
.L_k1_zero_sca:
    andq    $3, %r10
    testq   %r10, %r10
    jz      .L_k1_zero_done
    xorpd   %xmm0, %xmm0
.L_k1_zero_sca_loop:
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .L_k1_zero_sca_loop
.L_k1_zero_done:

    /* ---- Compute E = A * B ---- */
    movq    56(%rsp), %rdi            /* A_base */
    movq    64(%rsp), %rsi            /* B_base */
    movq    %r15, %rdx                /* row_E  = E_base            */
    xorq    %r8, %r8                  /* i = 0                      */

    /* stride_B = stride_E = nj * 8 */
    movq    %rbp, %r9
    shlq    $3, %r9                   /* r9 = stride_B              */

    movq    %rdi, %rcx                /* row_A  = A_base            */

.L_k1_outer_i:
    movq    %rsi, %r11                /* row_B_base = B_base        */
    xorq    %r10, %r10                /* k = 0                      */

.L_k1_middle_k:
    vbroadcastsd (%rcx), %ymm0        /* broadcast A[i,k]           */
    /* save i and k to free registers for vector loop */
    movq    %r8, %rdi                 /* save i (A_base no longer needed) */
    movq    %r10, %r8                 /* save k */
    /* vector loop over j (step 4) */
    movq    %rbp, %r10                /* r10 = nj */
    shrq    $2, %r10                  /* vec_count_j */
    xorq    %rax, %rax                /* j = 0 */
    testq   %r10, %r10
    jz      .L_k1_scalar_j
.L_k1_vector_j:
    vmovupd (%r11,%rax,8), %ymm1      /* load B[k,j..j+3]           */
    vmulpd  %ymm0, %ymm1, %ymm1       /* *= a                       */
    vmovupd (%rdx,%rax,8), %ymm2      /* load E[i,j..j+3]           */
    vaddpd  %ymm1, %ymm2, %ymm2       /* +=                         */
    vmovupd %ymm2, (%rdx,%rax,8)      /* store E[i,j..j+3]          */
    addq    $4, %rax
    decq    %r10
    jnz     .L_k1_vector_j
.L_k1_scalar_j:
    cmpq    %rbp, %rax
    jge     .L_k1_end_j
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .L_k1_scalar_j
.L_k1_end_j:
    /* restore k and i */
    movq    %r8, %r10                 /* restore k */
    movq    %rdi, %r8                 /* restore i */
    addq    $8, %rcx                  /* row_A += 8                 */
    addq    %r9, %r11                 /* row_B_base += stride_B     */
    incq    %r10
    cmpq    %r12, %r10                /* k < nk ?                   */
    jl      .L_k1_middle_k

    addq    %r9, %rdx                 /* row_E += stride_E          */
    incq    %r8
    cmpq    %rbx, %r8                 /* i < ni ?                   */
    jl      .L_k1_outer_i

    /* ------------------------------------------------------------
     * Kernel 2:  F = C * D      (nj×nm  ×  nm×nl  →  nj×nl)
     * ---------------------------------------------------------- */
    /* ---- Zero F (nj * nl elements) ---- */
    movq    72(%rsp), %rdi            /* F_base */
    movq    %rbp, %rax
    imulq   %r13, %rax                /* rax = nj * nl              */
    movq    %rax, %r10
    shrq    $2, %r10                  /* vec_count                  */
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r10, %r10
    jz      .L_k2_zero_sca
.L_k2_zero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %r10
    jnz     .L_k2_zero_vec
.L_k2_zero_sca:
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_k2_zero_done
    xorpd   %xmm0, %xmm0
.L_k2_zero_sca_loop:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .L_k2_zero_sca_loop
.L_k2_zero_done:

    /* ---- Compute F = C * D ---- */
    movq    80(%rsp), %rcx            /* C_base -> row_C            */
    movq    72(%rsp), %rdx            /* F_base -> row_F            */

    /* stride_C = nm * 8 */
    movq    %r14, %rsi
    shlq    $3, %rsi                  /* rsi = stride_C             */
    /* stride_D = stride_F = nl * 8 */
    movq    %r13, %r9
    shlq    $3, %r9                   /* r9 = stride_D              */

    xorq    %r8, %r8                  /* j = 0                      */

.L_k2_outer_j:
    /* reload D_base for this j iteration */
    movq    88(%rsp), %rdi            /* D_base */
    movq    %rdi, %r11                /* row_D_base = D_base        */
    xorq    %r10, %r10                /* m = 0                      */

.L_k2_middle_m:
    vbroadcastsd (%rcx), %ymm0        /* broadcast C[j,m]           */
    /* save j and m */
    movq    %r8, %rdi                 /* save j (D_base in r11, can reload next j) */
    movq    %r10, %r8                 /* save m */
    /* vector loop over l (step 4) */
    movq    %r13, %r10                /* r10 = nl */
    shrq    $2, %r10                  /* vec_count_l */
    xorq    %rax, %rax                /* l = 0 */
    testq   %r10, %r10
    jz      .L_k2_scalar_l
.L_k2_vector_l:
    vmovupd (%r11,%rax,8), %ymm1      /* load D[m,l..l+3]           */
    vmulpd  %ymm0, %ymm1, %ymm1       /* *= c                       */
    vmovupd (%rdx,%rax,8), %ymm2      /* load F[j,l..l+3]           */
    vaddpd  %ymm1, %ymm2, %ymm2       /* +=                         */
    vmovupd %ymm2, (%rdx,%rax,8)      /* store F[j,l..l+3]          */
    addq    $4, %rax
    decq    %r10
    jnz     .L_k2_vector_l
.L_k2_scalar_l:
    cmpq    %r13, %rax
    jge     .L_k2_end_l
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .L_k2_scalar_l
.L_k2_end_l:
    /* restore m and j */
    movq    %r8, %r10                 /* restore m */
    movq    %rdi, %r8                 /* restore j */
    addq    $8, %rcx                  /* row_C += 8                 */
    addq    %r9, %r11                 /* row_D_base += stride_D     */
    incq    %r10
    cmpq    %r14, %r10                /* m < nm ?                   */
    jl      .L_k2_middle_m

    /* row_C already advanced by nm*8 in the m loop, so no extra stride_C add */
    addq    %r9, %rdx                 /* row_F += stride_F          */
    incq    %r8
    cmpq    %rbp, %r8                 /* j < nj ?                   */
    jl      .L_k2_outer_j

    /* ------------------------------------------------------------
     * Kernel 3:  G = E * F      (ni×nj  ×  nj×nl  →  ni×nl)
     * ---------------------------------------------------------- */
    /* ---- Zero G (ni * nl elements) ---- */
    movq    96(%rsp), %rdi            /* G_base */
    movq    %rbx, %rax
    imulq   %r13, %rax                /* rax = ni * nl              */
    movq    %rax, %r10
    shrq    $2, %r10                  /* vec_count                  */
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r10, %r10
    jz      .L_k3_zero_sca
.L_k3_zero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %r10
    jnz     .L_k3_zero_vec
.L_k3_zero_sca:
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_k3_zero_done
    xorpd   %xmm0, %xmm0
.L_k3_zero_sca_loop:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .L_k3_zero_sca_loop
.L_k3_zero_done:

    /* ---- Compute G = E * F ---- */
    movq    96(%rsp), %rdi            /* G_base -> row_G            */
    movq    %r15, %rcx                /* row_E = E_base             */
    movq    72(%rsp), %rsi            /* F_base (constant)          */

    /* stride_E = nj * 8 */
    movq    %rbp, %r12
    shlq    $3, %r12                  /* r12 = stride_E             */
    /* stride_F = stride_G = nl * 8 */
    movq    %r13, %r9
    shlq    $3, %r9                   /* r9 = stride_F              */

    xorq    %r8, %r8                  /* i = 0                      */

.L_k3_outer_i:
    movq    %rsi, %r11                /* row_F_base = F_base        */
    xorq    %r10, %r10                /* j = 0                      */

.L_k3_middle_j:
    vbroadcastsd (%rcx), %ymm0        /* broadcast E[i,j]           */
    /* save i and j */
    movq    %r8, %rdx                 /* save i (rdx free) */
    movq    %r10, %r8                 /* save j */
    /* vector loop over l (step 4) */
    movq    %r13, %r10                /* r10 = nl */
    shrq    $2, %r10                  /* vec_count_l */
    xorq    %rax, %rax                /* l = 0 */
    testq   %r10, %r10
    jz      .L_k3_scalar_l
.L_k3_vector_l:
    vmovupd (%r11,%rax,8), %ymm1      /* load F[j,l..l+3]           */
    vmulpd  %ymm0, %ymm1, %ymm1       /* *= e                       */
    vmovupd (%rdi,%rax,8), %ymm2      /* load G[i,l..l+3]           */
    vaddpd  %ymm1, %ymm2, %ymm2       /* +=                         */
    vmovupd %ymm2, (%rdi,%rax,8)      /* store G[i,l..l+3]          */
    addq    $4, %rax
    decq    %r10
    jnz     .L_k3_vector_l
.L_k3_scalar_l:
    cmpq    %r13, %rax
    jge     .L_k3_end_l
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdi,%rax,8), %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    incq    %rax
    jmp     .L_k3_scalar_l
.L_k3_end_l:
    /* restore j and i */
    movq    %r8, %r10                 /* restore j */
    movq    %rdx, %r8                 /* restore i */
    addq    $8, %rcx                  /* row_E += 8                 */
    addq    %r9, %r11                 /* row_F_base += stride_F     */
    incq    %r10
    cmpq    %rbp, %r10                /* j < nj ?                   */
    jl      .L_k3_middle_j

    /* row_E already advanced by nj*8 in the j loop, so no extra stride_E add */
    addq    %r9, %rdi                 /* row_G += stride_G          */
    incq    %r8
    cmpq    %rbx, %r8                 /* i < ni ?                   */
    jl      .L_k3_outer_i

    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
