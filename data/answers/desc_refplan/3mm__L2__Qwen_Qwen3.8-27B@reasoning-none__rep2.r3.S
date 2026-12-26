    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbp
    pushq %rbx

    /*
     * Arguments on entry (System V):
     * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
     * [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
     *
     * After 6 pushes (48 bytes), the arguments are at:
     * [rsp+56]=A, [rsp+64]=B, [rsp+72]=F, [rsp+80]=C, [rsp+88]=D, [rsp+96]=G
     *
     * We save all arguments to the top of the stack for easy access.
     */

    /* Save sizes and pointers to stack */
    movq %rdi,  0(%rsp)   /* ni */
    movq %rsi,  8(%rsp)   /* nj */
    movq %rdx, 16(%rsp)   /* nk */
    movq %rcx, 24(%rsp)   /* nl */
    movq %r8,   32(%rsp)  /* nm */
    movq %r9,   40(%rsp)  /* E  */
    movq 56(%rsp), 48(%rsp)  /* A */
    movq 64(%rsp), 56(%rsp)  /* B */
    movq 72(%rsp), 64(%rsp)  /* F */
    movq 80(%rsp), 72(%rsp)  /* C */
    movq 88(%rsp), 80(%rsp)  /* D */
    movq 96(%rsp), 88(%rsp)  /* G */

    /*
     * Product 1: E = A * B
     * E (ni x nj) = A (ni x nk) * B (nk x nj)
     * p = ni, r = nk, q = nj
     * X = E, Y = A, Z = B
     */

    movq 0(%rsp),  %r10    /* p = ni */
    movq 16(%rsp), %r11    /* r = nk */
    movq 8(%rsp),  %r12    /* q = nj */
    movq 40(%rsp), %r13    /* X = E */
    movq 48(%rsp), %r14    /* Y = A */
    movq 56(%rsp), %r15    /* Z = B */

    xorl %ebx, %ebx        /* i = 0 */

    /* Precompute q & -4 for vector loop */
    movq %r12, %r8
    andq $-4, %r8          /* r8 = q & -4 */

    cmpq $1, %r10
    jb .Lp1_done           /* if p < 1, skip (but p >= 1 guaranteed) */

.Lp1_i:
    /*
     * For row i of E:
     *   Zero out E[i][0..q-1]
     *   Compute E[i][j] = sum_k A[i][k] * B[k][j] for j in 0..q-1
     */

    /* Pointers for row i */
    /* A_row = &A[i * nk + 0] */
    movq %r14, %rax
    imulq %rbx, %rbx       /* rbx * 1, but we need rbx * nk */
    /* Actually, let's use a different approach */
    /* Reset rbx since we corrupted it */

    /* Let me redo this more carefully */
    /* We'll use rbx as i, and compute addresses on the fly */

    /* Zero out row i of E: E[i][0..q-1] */
    /* E_row = E + i * q * 8 */
    movq %r13, %rax
    movq %rbx, %rcx
    imulq %r12, %rcx       /* rcx = i * q */
    salq $3, %rcx          /* rcx = i * q * 8 */
    addq %rcx, %rax        /* rax = &E[i][0] */

    /* Zero the row */
    movq %r12, %rdx
    testq %rdx, %rdx
    jz .Lp1_zero_done

.Lp1_zero:
    movsd $0.0, (%rax)
    addq $8, %rax
    decq %rdx
    jnz .Lp1_zero
.Lp1_zero_done:

    /* If r == 0, E[i] remains zero (but r >= 1 guaranteed) */
    cmpq $1, %r11
    jb .Lp1_i_next

    /* Set up pointers for inner loop */
    /* A_row = &A[i * nk + 0] */
    movq %r14, %rax
    movq %rbx, %rcx
    imulq %r11, %rcx       /* rcx = i * nk */
    salq $3, %rcx
    addq %rcx, %rax        /* rax = &A[i][0] */

    /* B_row = &B[0][0] */
    movq %r15, %rbp        /* rbp = &B[0][0] */

    /* E_row = &E[i][0] */
    movq %r13, %rdx
    movq %rbx, %rcx
    imulq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %rdx        /* rdx = &E[i][0] */

    /* k loop */
    movq %r11, %rcx        /* k count */

.Lp1_k:
    /* Load A[i][k] and broadcast */
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vector part: process 4 doubles at a time for j < q & -4 */
    cmpq $0, %r8
    je .Lp1_k_scalar

    xorl %r9d, %r9d        /* j_offset = 0 */

.Lp1_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp1_k_vec

.Lp1_k_scalar:
    /* Scalar tail: from j = r8 to q-1 */
    movq %r8, %r9          /* r9 = start of scalar part */
    cmpq %r9, %r12
    jge .Lp1_k_next

.Lp1_k_scalar_loop:
    vmulsd (%rbp,%r9,8), %xmm0, %xmm1
    vaddsd (%rdx,%r9,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%r9,8)
    addq $1, %r9
    cmpq %r9, %r12
    jb .Lp1_k_scalar_loop

.Lp1_k_next:
    /* Advance pointers */
    addq $8, %rax          /* A_row += 1 element */
    movq %r12, %rcx
    salq $3, %rcx          /* rcx = q * 8 */
    addq %rcx, %rbp        /* B_row += q elements */
    decq %r11
    jnz .Lp1_k

.Lp1_i_next:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp1_i

.Lp1_done:

    /*
     * Product 2: F = C * D
     * F (nj x nl) = C (nj x nm) * D (nm x nl)
     * p = nj, r = nm, q = nl
     * X = F, Y = C, Z = D
     */

    movq 8(%rsp),  %r10    /* p = nj */
    movq 32(%rsp), %r11    /* r = nm */
    movq 24(%rsp), %r12    /* q = nl */
    movq 64(%rsp), %r13    /* X = F */
    movq 72(%rsp), %r14    /* Y = C */
    movq 80(%rsp), %r15    /* Z = D */

    xorl %ebx, %ebx        /* i = 0 */

    /* Precompute q & -4 for vector loop */
    movq %r12, %r8
    andq $-4, %r8          /* r8 = q & -4 */

    cmpq $1, %r10
    jb .Lp2_done

.Lp2_i:
    /* Zero out row i of F */
    movq %r13, %rax
    movq %rbx, %rcx
    imulq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %rax        /* rax = &F[i][0] */

    movq %r12, %rdx
    testq %rdx, %rdx
    jz .Lp2_zero_done

.Lp2_zero:
    movsd $0.0, (%rax)
    addq $8, %rax
    decq %rdx
    jnz .Lp2_zero
.Lp2_zero_done:

    cmpq $1, %r11
    jb .Lp2_i_next

    /* C_row = &C[i * nm + 0] */
    movq %r14, %rax
    movq %rbx, %rcx
    imulq %r11, %rcx
    salq $3, %rcx
    addq %rcx, %rax

    /* D_row = &D[0][0] */
    movq %r15, %rbp

    /* F_row = &F[i * nl + 0] */
    movq %r13, %rdx
    movq %rbx, %rcx
    imulq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %rdx

    movq %r11, %rcx        /* k count */

.Lp2_k:
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    cmpq $0, %r8
    je .Lp2_k_scalar

    xorl %r9d, %r9d

.Lp2_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp2_k_vec

.Lp2_k_scalar:
    movq %r8, %r9
    cmpq %r9, %r12
    jge .Lp2_k_next

.Lp2_k_scalar_loop:
    vmulsd (%rbp,%r9,8), %xmm0, %xmm1
    vaddsd (%rdx,%r9,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%r9,8)
    addq $1, %r9
    cmpq %r9, %r12
    jb .Lp2_k_scalar_loop

.Lp2_k_next:
    addq $8, %rax
    movq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %rbp
    decq %r11
    jnz .Lp2_k

.Lp2_i_next:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp2_i

.Lp2_done:

    /*
     * Product 3: G = E * F
     * G (ni x nl) = E (ni x nj) * F (nj x nl)
     * p = ni, r = nj, q = nl
     * X = G, Y = E, Z = F
     */

    movq 0(%rsp),  %r10    /* p = ni */
    movq 8(%rsp),  %r11    /* r = nj */
    movq 24(%rsp), %r12    /* q = nl */
    movq 88(%rsp), %r13    /* X = G */
    movq 40(%rsp), %r14    /* Y = E */
    movq 64(%rsp), %r15    /* Z = F */

    xorl %ebx, %ebx        /* i = 0 */

    /* Precompute q & -4 for vector loop */
    movq %r12, %r8
    andq $-4, %r8          /* r8 = q & -4 */

    cmpq $1, %r10
    jb .Lp3_done

.Lp3_i:
    /* Zero out row i of G */
    movq %r13, %rax
    movq %rbx, %rcx
    imulq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %rax        /* rax = &G[i][0] */

    movq %r12, %rdx
    testq %rdx, %rdx
    jz .Lp3_zero_done

.Lp3_zero:
    movsd $0.0, (%rax)
    addq $8, %rax
    decq %rdx
    jnz .Lp3_zero
.Lp3_zero_done:

    cmpq $1, %r11
    jb .Lp3_i_next

    /* E_row = &E[i * nj + 0] */
    movq %r14, %rax
    movq %rbx, %rcx
    imulq %r11, %rcx
    salq $3, %rcx
    addq %rcx, %rax

    /* F_row = &F[0][0] */
    movq %r15, %rbp

    /* G_row = &G[i * nl + 0] */
    movq %r13, %rdx
    movq %rbx, %rcx
    imulq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %rdx

    movq %r11, %rcx        /* k count */

.Lp3_k:
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    cmpq $0, %r8
    je .Lp3_k_scalar

    xorl %r9d, %r9d

.Lp3_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp3_k_vec

.Lp3_k_scalar:
    movq %r8, %r9
    cmpq %r9, %r12
    jge .Lp3_k_next

.Lp3_k_scalar_loop:
    vmulsd (%rbp,%r9,8), %xmm0, %xmm1
    vaddsd (%rdx,%r9,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%r9,8)
    addq $1, %r9
    cmpq %r9, %r12
    jb .Lp3_k_scalar_loop

.Lp3_k_next:
    addq $8, %rax
    movq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %rbp
    decq %r11
    jnz .Lp3_k

.Lp3_i_next:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp3_i

.Lp3_done:

    vzeroupper
    popq %rbx
    popq %rbp
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    ret

    .size mm3, .-mm3
