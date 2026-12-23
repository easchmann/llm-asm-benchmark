    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Preserve dimensions and E's base address. */
    movq %rdi, %r12             /* ni */
    movq %rsi, %r13             /* nj */
    movq %rdx, %r14             /* nk */
    movq %rcx, %r15             /* nl */
    movq %r8, %rbx              /* nm */
    movq %r9, %r10              /* E */

    /*
     * E = A * B
     * r8 = i, rcx = j, rax = k
     * rdi = current A row, rsi = current E row
     * r9 = sizeof(B row) = sizeof(E row) = 8*nj
     */
    movq 16(%rbp), %rdi         /* A */
    movq %r10, %rsi             /* E */
    leaq 0(,%r13,8), %r9
    movq %r13, %r11
    andq $-4, %r11              /* nj rounded down to a multiple of 4 */
    xorq %r8, %r8

.L_e_row:
    xorq %rcx, %rcx

.L_e_vector_test:
    cmpq %r11, %rcx
    jae .L_e_scalar_test

    vxorpd %ymm0, %ymm0, %ymm0
    movq 24(%rbp), %rdx         /* B */
    leaq (%rdx,%rcx,8), %rdx    /* &B[0][j] */
    xorq %rax, %rax

.L_e_vector_k:
    vbroadcastsd (%rdi,%rax,8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq %r9, %rdx
    incq %rax
    cmpq %r14, %rax
    jb .L_e_vector_k

    vmovupd %ymm0, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_e_vector_test

.L_e_scalar_test:
    cmpq %r13, %rcx
    jae .L_e_row_done

    vxorpd %xmm0, %xmm0, %xmm0
    movq 24(%rbp), %rdx         /* B */
    leaq (%rdx,%rcx,8), %rdx
    xorq %rax, %rax

.L_e_scalar_k:
    vmovsd (%rdi,%rax,8), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq %r9, %rdx
    incq %rax
    cmpq %r14, %rax
    jb .L_e_scalar_k

    vmovsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_e_scalar_test

.L_e_row_done:
    leaq (%rdi,%r14,8), %rdi    /* Advance A by one row (8*nk). */
    addq %r9, %rsi              /* Advance E by one row. */
    incq %r8
    cmpq %r12, %r8
    jb .L_e_row

    /*
     * F = C * D
     * rdi = current C row, rsi = current F row
     * r9 = sizeof(D row) = sizeof(F row) = 8*nl
     */
    movq 40(%rbp), %rdi         /* C */
    movq 32(%rbp), %rsi         /* F */
    leaq 0(,%r15,8), %r9
    movq %r15, %r11
    andq $-4, %r11              /* nl rounded down to a multiple of 4 */
    xorq %r8, %r8

.L_f_row:
    xorq %rcx, %rcx

.L_f_vector_test:
    cmpq %r11, %rcx
    jae .L_f_scalar_test

    vxorpd %ymm0, %ymm0, %ymm0
    movq 48(%rbp), %rdx         /* D */
    leaq (%rdx,%rcx,8), %rdx    /* &D[0][j] */
    xorq %rax, %rax

.L_f_vector_k:
    vbroadcastsd (%rdi,%rax,8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq %r9, %rdx
    incq %rax
    cmpq %rbx, %rax
    jb .L_f_vector_k

    vmovupd %ymm0, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_f_vector_test

.L_f_scalar_test:
    cmpq %r15, %rcx
    jae .L_f_row_done

    vxorpd %xmm0, %xmm0, %xmm0
    movq 48(%rbp), %rdx         /* D */
    leaq (%rdx,%rcx,8), %rdx
    xorq %rax, %rax

.L_f_scalar_k:
    vmovsd (%rdi,%rax,8), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq %r9, %rdx
    incq %rax
    cmpq %rbx, %rax
    jb .L_f_scalar_k

    vmovsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_f_scalar_test

.L_f_row_done:
    leaq (%rdi,%rbx,8), %rdi    /* Advance C by one row (8*nm). */
    addq %r9, %rsi              /* Advance F by one row. */
    incq %r8
    cmpq %r13, %r8
    jb .L_f_row

    /*
     * G = E * F
     * rdi = current E row, rsi = current G row
     * r14 = sizeof(E row) = 8*nj
     * r9 = sizeof(F row) = sizeof(G row) = 8*nl
     */
    leaq 0(,%r13,8), %r14
    movq %r10, %rdi             /* E */
    movq 56(%rbp), %rsi         /* G */
    leaq 0(,%r15,8), %r9
    movq %r15, %r11
    andq $-4, %r11
    xorq %r8, %r8

.L_g_row:
    xorq %rcx, %rcx

.L_g_vector_test:
    cmpq %r11, %rcx
    jae .L_g_scalar_test

    vxorpd %ymm0, %ymm0, %ymm0
    movq 32(%rbp), %rdx         /* F */
    leaq (%rdx,%rcx,8), %rdx    /* &F[0][j] */
    xorq %rax, %rax

.L_g_vector_k:
    vbroadcastsd (%rdi,%rax,8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq %r9, %rdx
    incq %rax
    cmpq %r13, %rax
    jb .L_g_vector_k

    vmovupd %ymm0, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_g_vector_test

.L_g_scalar_test:
    cmpq %r15, %rcx
    jae .L_g_row_done

    vxorpd %xmm0, %xmm0, %xmm0
    movq 32(%rbp), %rdx         /* F */
    leaq (%rdx,%rcx,8), %rdx
    xorq %rax, %rax

.L_g_scalar_k:
    vmovsd (%rdi,%rax,8), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq %r9, %rdx
    incq %rax
    cmpq %r13, %rax
    jb .L_g_scalar_k

    vmovsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_g_scalar_test

.L_g_row_done:
    addq %r14, %rdi             /* Advance E by one row. */
    addq %r9, %rsi              /* Advance G by one row. */
    incq %r8
    cmpq %r12, %r8
    jb .L_g_row

    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
