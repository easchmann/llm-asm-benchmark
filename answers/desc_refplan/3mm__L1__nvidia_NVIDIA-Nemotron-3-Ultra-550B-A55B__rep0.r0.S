.globl mm3
.type mm3, @function
mm3:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*------------------------------------------------------------
     * Product 1: E = A * B
     *   p = ni (rdi), r = nk (rdx), q = nj (rsi)
     *   X = E (r9),     Y = A (56(%rsp)), Z = B (64(%rsp))
     *----------------------------------------------------------*/
    movq    56(%rsp), %r14        /* Y_base = A */
    movq    64(%rsp), %r12        /* Z_base = B */
    movq    %r9, %r13             /* X_row_ptr = E */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %rsi, %r10            /* vec_limit = nj & -4 */
    andq    $-4, %r10

.Lp1_i_loop:
    cmpq    %rdi, %rbx            /* i < ni ? */
    jge     .Lp1_done

    /* Zero row i of E (length nj) */
    vxorps  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax            /* j = 0 */
.Lp1_zero_vec:
    cmpq    %r10, %rax
    jge     .Lp1_zero_sca
    vmovupd %ymm1, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Lp1_zero_vec
.Lp1_zero_sca:
    cmpq    %rsi, %rax            /* nj */
    jge     .Lp1_zero_done
    movq    $0, (%r13, %rax, 8)
    incq    %rax
    jmp     .Lp1_zero_sca
.Lp1_zero_done:

    xorq    %rbp, %rbp            /* k = 0 */
    movq    %r12, %r15            /* Z_row_ptr = B */
.Lp1_k_loop:
    cmpq    %rdx, %rbp            /* k < nk ? */
    jge     .Lp1_k_done

    /* Broadcast A[i][k] */
    vbroadcastsd (%r14, %rbp, 8), %ymm0

    xorq    %rax, %rax            /* j = 0 */
.Lp1_j_vec:
    cmpq    %r10, %rax
    jge     .Lp1_j_sca
    vmovupd (%r15, %rax, 8), %ymm1        /* Z[k][j] */
    vmovupd (%r13, %rax, 8), %ymm2        /* X[i][j] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Lp1_j_vec
.Lp1_j_sca:
    cmpq    %rsi, %rax            /* nj */
    jge     .Lp1_j_done
    vmovsd  (%r15, %rax, 8), %xmm1
    vmovsd  (%r13, %rax, 8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13, %rax, 8)
    incq    %rax
    jmp     .Lp1_j_sca
.Lp1_j_done:

    addq    $1, %rbp
    leaq    (%r15, %rsi, 8), %r15 /* Z_row_ptr += nj*8 */
    jmp     .Lp1_k_loop
.Lp1_k_done:

    addq    $1, %rbx
    leaq    (%r13, %rsi, 8), %r13 /* X_row_ptr += nj*8 */
    leaq    (%r14, %rdx, 8), %r14 /* Y_row_ptr += nk*8 */
    jmp     .Lp1_i_loop
.Lp1_done:

    /*------------------------------------------------------------
     * Product 2: F = C * D
     *   p = nj (rsi), r = nm (r8), q = nl (rcx)
     *   X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
     *----------------------------------------------------------*/
    movq    80(%rsp), %r14        /* Y_base = C */
    movq    88(%rsp), %r12        /* Z_base = D */
    movq    72(%rsp), %r13        /* X_row_ptr = F */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %rcx, %r10            /* vec_limit = nl & -4 */
    andq    $-4, %r10

.Lp2_i_loop:
    cmpq    %rsi, %rbx            /* i < nj ? */
    jge     .Lp2_done

    vxorps  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax
.Lp2_zero_vec:
    cmpq    %r10, %rax
    jge     .Lp2_zero_sca
    vmovupd %ymm1, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Lp2_zero_vec
.Lp2_zero_sca:
    cmpq    %rcx, %rax            /* nl */
    jge     .Lp2_zero_done
    movq    $0, (%r13, %rax, 8)
    incq    %rax
    jmp     .Lp2_zero_sca
.Lp2_zero_done:

    xorq    %rbp, %rbp
    movq    %r12, %r15            /* Z_row_ptr = D */
.Lp2_k_loop:
    cmpq    %r8, %rbp             /* k < nm ? */
    jge     .Lp2_k_done

    vbroadcastsd (%r14, %rbp, 8), %ymm0  /* C[i][k] */

    xorq    %rax, %rax
.Lp2_j_vec:
    cmpq    %r10, %rax
    jge     .Lp2_j_sca
    vmovupd (%r15, %rax, 8), %ymm1
    vmovupd (%r13, %rax, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Lp2_j_vec
.Lp2_j_sca:
    cmpq    %rcx, %rax            /* nl */
    jge     .Lp2_j_done
    vmovsd  (%r15, %rax, 8), %xmm1
    vmovsd  (%r13, %rax, 8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13, %rax, 8)
    incq    %rax
    jmp     .Lp2_j_sca
.Lp2_j_done:

    addq    $1, %rbp
    leaq    (%r15, %rcx, 8), %r15 /* Z_row_ptr += nl*8 */
    jmp     .Lp2_k_loop
.Lp2_k_done:

    addq    $1, %rbx
    leaq    (%r13, %rcx, 8), %r13 /* X_row_ptr += nl*8 */
    leaq    (%r14, %r8, 8), %r14  /* Y_row_ptr += nm*8 */
    jmp     .Lp2_i_loop
.Lp2_done:

    /*------------------------------------------------------------
     * Product 3: G = E * F
     *   p = ni (rdi), r = nj (rsi), q = nl (rcx)
     *   X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
     *----------------------------------------------------------*/
    movq    %r9, %r14             /* Y_base = E */
    movq    72(%rsp), %r12        /* Z_base = F */
    movq    96(%rsp), %r13        /* X_row_ptr = G */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %rcx, %r10            /* vec_limit = nl & -4 */
    andq    $-4, %r10

.Lp3_i_loop:
    cmpq    %rdi, %rbx            /* i < ni ? */
    jge     .Lp3_done

    vxorps  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax
.Lp3_zero_vec:
    cmpq    %r10, %rax
    jge     .Lp3_zero_sca
    vmovupd %ymm1, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Lp3_zero_vec
.Lp3_zero_sca:
    cmpq    %rcx, %rax            /* nl */
    jge     .Lp3_zero_done
    movq    $0, (%r13, %rax, 8)
    incq    %rax
    jmp     .Lp3_zero_sca
.Lp3_zero_done:

    xorq    %rbp, %rbp
    movq    %r12, %r15            /* Z_row_ptr = F */
.Lp3_k_loop:
    cmpq    %rsi, %rbp            /* k < nj ? */
    jge     .Lp3_k_done

    vbroadcastsd (%r14, %rbp, 8), %ymm0  /* E[i][k] */

    xorq    %rax, %rax
.Lp3_j_vec:
    cmpq    %r10, %rax
    jge     .Lp3_j_sca
    vmovupd (%r15, %rax, 8), %ymm1
    vmovupd (%r13, %rax, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Lp3_j_vec
.Lp3_j_sca:
    cmpq    %rcx, %rax            /* nl */
    jge     .Lp3_j_done
    vmovsd  (%r15, %rax, 8), %xmm1
    vmovsd  (%r13, %rax, 8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13, %rax, 8)
    incq    %rax
    jmp     .Lp3_j_sca
.Lp3_j_done:

    addq    $1, %rbp
    leaq    (%r15, %rcx, 8), %r15 /* Z_row_ptr += nl*8 */
    jmp     .Lp3_k_loop
.Lp3_k_done:

    addq    $1, %rbx
    leaq    (%r13, %rcx, 8), %r13 /* X_row_ptr += nl*8 */
    leaq    (%r14, %rsi, 8), %r14 /* Y_row_ptr += nj*8 */
    jmp     .Lp3_i_loop
.Lp3_done:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size mm3, .-mm3
