    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    /* Save sizes in callee-saved registers */
    movq    %rdi, %rbx          /* ni */
    movq    %rsi, %r12          /* nj */
    movq    %rdx, %r13          /* nk */
    movq    %rcx, %r14          /* nl */
    movq    %r8,  %r15          /* nm */
    movq    %r9,  %rbp          /* E */

    /* ---- Product 1: E = A * B, p=ni, r=nk, q=nj ---- */
    /* rdi = A, rsi = B, rdx = E, rcx = ni, r8 = nj, r9 = nk */
    movq    56(%rsp), %rdi      /* A */
    movq    64(%rsp), %rsi      /* B */
    movq    %rbp, %rdx          /* E */
    movq    %rbx, %rcx          /* ni */
    movq    %r12, %r8           /* nj */
    movq    %r13, %r9           /* nk */

    /* matmul: for i in 0..p-1 */
    xorl    %r10d, %r10d        /* i = 0 */
L1_i:
    cmpq    %rcx, %r10
    jge     L1_done

    /* zero row i of X */
    xorl    %r11d, %r11d        /* j = 0 */
L1_zero:
    cmpq    %r8, %r11
    jge     L1_zero_done
    movq    $0, (%rdx,%r11,8)
    incq    %r11
    jmp     L1_zero
L1_zero_done:

    /* k loop */
    xorl    %r11d, %r11d        /* k = 0 */
L1_k:
    cmpq    %r9, %r11
    jge     L1_next_i

    /* broadcast Y[i][k] */
    vbroadcastsd (%rdi,%r11,8), %ymm0

    /* vector part: j = 0 .. q-4 step 4 */
    xorl    %r13d, %r13d        /* j = 0 */
    movq    %r8, %rax
    andq    $-4, %rax           /* vector limit */
L1_j_vec:
    cmpq    %rax, %r13
    jge     L1_j_scalar
    vmovupd (%rdx,%r13,8), %ymm1   /* X[i][j..j+3] */
    vmovupd (%rsi,%r13,8), %ymm2   /* Z[k][j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r13,8)
    addq    $4, %r13
    jmp     L1_j_vec

L1_j_scalar:
    /* scalar tail */
L1_j_tail:
    cmpq    %r8, %r13
    jge     L1_k_done
    movsd   (%rdx,%r13,8), %xmm1
    movsd   (%rsi,%r13,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdx,%r13,8)
    incq    %r13
    jmp     L1_j_tail

L1_k_done:
    incq    %r11
    addq    %r8, %rsi           /* Z += q (advance to next row of Z) */
    jmp     L1_k

L1_next_i:
    addq    %r8, %rdx           /* X += q (next row) */
    addq    %r9, %rdi           /* Y += r (next row of A) */
    movq    64(%rsp), %rsi      /* reset Z to start of B */
    incq    %r10
    jmp     L1_i
L1_done:

    /* ---- Product 2: F = C * D, p=nj, r=nm, q=nl ---- */
    movq    80(%rsp), %rdi      /* C */
    movq    88(%rsp), %rsi      /* D */
    movq    72(%rsp), %rdx      /* F */
    movq    %r12, %rcx          /* nj */
    movq    %r14, %r8           /* nl */
    movq    %r15, %r9           /* nm */

    xorl    %r10d, %r10d        /* i = 0 */
L2_i:
    cmpq    %rcx, %r10
    jge     L2_done

    /* zero row */
    xorl    %r11d, %r11d
L2_zero:
    cmpq    %r8, %r11
    jge     L2_zero_done
    movq    $0, (%rdx,%r11,8)
    incq    %r11
    jmp     L2_zero
L2_zero_done:

    /* k loop */
    xorl    %r11d, %r11d
L2_k:
    cmpq    %r9, %r11
    jge     L2_next_i

    vbroadcastsd (%rdi,%r11,8), %ymm0

    xorl    %r13d, %r13d
    movq    %r8, %rax
    andq    $-4, %rax
L2_j_vec:
    cmpq    %rax, %r13
    jge     L2_j_scalar
    vmovupd (%rdx,%r13,8), %ymm1
    vmovupd (%rsi,%r13,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r13,8)
    addq    $4, %r13
    jmp     L2_j_vec

L2_j_scalar:
L2_j_tail:
    cmpq    %r8, %r13
    jge     L2_k_done
    movsd   (%rdx,%r13,8), %xmm1
    movsd   (%rsi,%r13,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdx,%r13,8)
    incq    %r13
    jmp     L2_j_tail

L2_k_done:
    incq    %r11
    addq    %r8, %rsi
    jmp     L2_k

L2_next_i:
    addq    %r8, %rdx
    addq    %r9, %rdi
    movq    88(%rsp), %rsi
    incq    %r10
    jmp     L2_i
L2_done:

    /* ---- Product 3: G = E * F, p=ni, r=nj, q=nl ---- */
    movq    %rbp, %rdi          /* E */
    movq    72(%rsp), %rsi      /* F */
    movq    96(%rsp), %rdx      /* G */
    movq    %rbx, %rcx          /* ni */
    movq    %r14, %r8           /* nl */
    movq    %r12, %r9           /* nj */

    xorl    %r10d, %r10d
L3_i:
    cmpq    %rcx, %r10
    jge     L3_done

    xorl    %r11d, %r11d
L3_zero:
    cmpq    %r8, %r11
    jge     L3_zero_done
    movq    $0, (%rdx,%r11,8)
    incq    %r11
    jmp     L3_zero
L3_zero_done:

    xorl    %r11d, %r11d
L3_k:
    cmpq    %r9, %r11
    jge     L3_next_i

    vbroadcastsd (%rdi,%r11,8), %ymm0

    xorl    %r13d, %r13d
    movq    %r8, %rax
    andq    $-4, %rax
L3_j_vec:
    cmpq    %rax, %r13
    jge     L3_j_scalar
    vmovupd (%rdx,%r13,8), %ymm1
    vmovupd (%rsi,%r13,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r13,8)
    addq    $4, %r13
    jmp     L3_j_vec

L3_j_scalar:
L3_j_tail:
    cmpq    %r8, %r13
    jge     L3_k_done
    movsd   (%rdx,%r13,8), %xmm1
    movsd   (%rsi,%r13,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdx,%r13,8)
    incq    %r13
    jmp     L3_j_tail

L3_k_done:
    incq    %r11
    addq    %r8, %rsi
    jmp     L3_k

L3_next_i:
    addq    %r8, %rdx
    addq    %r9, %rdi
    movq    72(%rsp), %rsi
    incq    %r10
    jmp     L3_i
L3_done:

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
