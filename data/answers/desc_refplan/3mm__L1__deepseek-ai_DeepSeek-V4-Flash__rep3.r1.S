    .text
    .globl mm3

/* void mm3(long ni, long nj, long nk, long nl, long nm,
           double *E, const double *A, const double *B,
           double *F, const double *C, const double *D, double *G) */

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* After pushes, stack args are at:
       A: 8+48=56(%rsp)
       B: 16+48=64(%rsp)
       F: 24+48=72(%rsp)
       C: 32+48=80(%rsp)
       D: 40+48=88(%rsp)
       G: 48+48=96(%rsp)
    */

    /* Save parameters in callee-saved regs */
    movq %rdi, %r12   /* ni */
    movq %rsi, %r13   /* nj */
    movq %rdx, %r14   /* nk */
    movq %rcx, %r15   /* nl */
    movq %r8,  %rbx   /* nm */
    movq %r9,  %rbp   /* E */

    /* Load pointers from stack */
    movq 56(%rsp), %r8   /* A */
    movq 64(%rsp), %r9   /* B */
    movq 72(%rsp), %r10  /* F */
    movq 80(%rsp), %r11  /* C */
    movq 88(%rsp), %rdx  /* D */
    movq 96(%rsp), %rcx  /* G */

    /* ************** E = A * B ************** */
    /* ni in r12, nk in r14, nj in r13 */
    /* E in rbp, A in r8, B in r9 */

    xorq %rax, %rax   /* i = 0 */
.L_E_i:
    cmpq %r12, %rax
    jge .L_E_done

    /* zero row i of E */
    movq %rbp, %r10   /* row pointer */
    imulq %r13, %rax  /* i*nj */
    addq %rax, %r10
    xorq %rcx, %rcx   /* j = 0 */
.L_E_zero:
    cmpq %r13, %rcx
    jge .L_E_zero_done
    movq $0, (%r10,%rcx,8)
    incq %rcx
    jmp .L_E_zero
.L_E_zero_done:
    /* restore i */
    xorq %rdx, %rdx
    movq %r13, %rcx
    divq %rcx
    movq %rax, %r10   /* save i */

    xorq %r11, %r11   /* k = 0 */
.L_E_k:
    cmpq %r14, %r11
    jge .L_E_k_done

    /* broadcast A[i][k] */
    movq %r8, %rax
    imulq %r14, %r10  /* i*nk */
    addq %r11, %r10
    vbroadcastsd (%rax,%r10,8), %ymm0
    /* restore i */
    movq %r10, %rax
    xorq %rdx, %rdx
    movq %r14, %rcx
    divq %rcx
    movq %rax, %r10   /* i */

    /* vector part: j = 0..nj-4 step 4 */
    xorq %rcx, %rcx   /* j = 0 */
.L_E_j_vec:
    cmpq %r13, %rcx
    jge .L_E_j_scalar
    leaq 4(%rcx), %rdx
    cmpq %r13, %rdx
    jg .L_E_j_scalar

    /* load B[k][j..j+3] */
    movq %r9, %rax
    imulq %r13, %r11  /* k*nj */
    addq %rcx, %r11
    vmovupd (%rax,%r11,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    /* load E[i][j..j+3] */
    movq %r10, %rax
    imulq %r13, %rax  /* i*nj */
    addq %rcx, %rax
    vmovupd (%rbp,%rax,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rax,8)

    /* restore k */
    movq %r11, %rax
    xorq %rdx, %rdx
    movq %r13, %rcx
    divq %rcx
    movq %rax, %r11

    addq $4, %rcx
    jmp .L_E_j_vec

.L_E_j_scalar:
    /* scalar tail */
.L_E_j_scalar_loop:
    cmpq %r13, %rcx
    jge .L_E_j_done

    movq %r9, %rax
    imulq %r13, %r11  /* k*nj */
    addq %rcx, %r11
    movsd (%rax,%r11,8), %xmm1
    vpermilpd $0, %xmm0, %xmm0  /* duplicate low */
    mulsd %xmm1, %xmm0

    movq %r10, %rax
    imulq %r13, %rax  /* i*nj */
    addq %rcx, %rax
    addsd (%rbp,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)

    /* restore k */
    movq %r11, %rax
    xorq %rdx, %rdx
    movq %r13, %rcx
    divq %rcx
    movq %rax, %r11

    incq %rcx
    jmp .L_E_j_scalar_loop
.L_E_j_done:

    incq %r11  /* k++ */
    jmp .L_E_k
.L_E_k_done:

    incq %r10  /* i++ */
    movq %r10, %rax
    jmp .L_E_i
.L_E_done:

    /* ************** F = C * D ************** */
    /* nj in r13, nm in rbx, nl in r15 */
    /* F in r10 (already has F address), C in r11, D in rdx */

    xorq %rax, %rax   /* i = 0 */
.L_F_i:
    cmpq %r13, %rax
    jge .L_F_done

    /* zero row i of F */
    movq %r10, %rcx   /* row pointer */
    imulq %r15, %rax  /* i*nl */
    addq %rax, %rcx
    xorq %rdi, %rdi   /* j = 0 */
.L_F_zero:
    cmpq %r15, %rdi
    jge .L_F_zero_done
    movq $0, (%rcx,%rdi,8)
    incq %rdi
    jmp .L_F_zero
.L_F_zero_done:
    /* restore i */
    xorq %rdx, %rdx
    movq %r15, %rcx
    divq %rcx
    movq %rax, %rdi   /* save i */

    xorq %rsi, %rsi   /* k = 0 */
.L_F_k:
    cmpq %rbx, %rsi
    jge .L_F_k_done

    /* broadcast C[i][k] */
    movq %r11, %rax
    imulq %rbx, %rdi  /* i*nm */
    addq %rsi, %rdi
    vbroadcastsd (%rax,%rdi,8), %ymm0
    /* restore i */
    movq %rdi, %rax
    xorq %rdx, %rdx
    movq %rbx, %rcx
    divq %rcx
    movq %rax, %rdi   /* i */

    /* vector part */
    xorq %rcx, %rcx   /* j = 0 */
.L_F_j_vec:
    cmpq %r15, %rcx
    jge .L_F_j_scalar
    leaq 4(%rcx), %rdx
    cmpq %r15, %rdx
    jg .L_F_j_scalar

    /* load D[k][j..j+3] */
    movq %rdx, %rax   /* save temp */
    movq %rdx, %r8    /* D pointer is in rdx, so save */
    movq 88(%rsp), %rdx   /* restore D pointer (since we use rdx) */
    imulq %r15, %rsi  /* k*nl */
    addq %rcx, %rsi
    vmovupd (%rdx,%rsi,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    /* load F[i][j..j+3] */
    movq %rdi, %rax
    imulq %r15, %rax  /* i*nl */
    addq %rcx, %rax
    vmovupd (%r10,%rax,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rax,8)

    /* restore k */
    movq %rsi, %rax
    xorq %rdx, %rdx
    movq %r15, %rcx
    divq %rcx
    movq %rax, %rsi

    addq $4, %rcx
    jmp .L_F_j_vec

.L_F_j_scalar:
.L_F_j_scalar_loop:
    cmpq %r15, %rcx
    jge .L_F_j_done

    /* load D[k][j] */
    movq %rdx, %rax
    movq 88(%rsp), %rdx
    imulq %r15, %rsi  /* k*nl */
    addq %rcx, %rsi
    movsd (%rdx,%rsi,8), %xmm1
    vpermilpd $0, %xmm0, %xmm0
    mulsd %xmm1, %xmm0

    /* add to F[i][j] */
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    addsd (%r10,%rax,8), %xmm0
    movsd %xmm0, (%r10,%rax,8)

    /* restore k */
    movq %rsi, %rax
    xorq %rdx, %rdx
    movq %r15, %rcx
    divq %rcx
    movq %rax, %rsi

    incq %rcx
    jmp .L_F_j_scalar_loop
.L_F_j_done:

    incq %rsi
    jmp .L_F_k
.L_F_k_done:

    incq %rdi
    movq %rdi, %rax
    jmp .L_F_i
.L_F_done:

    /* ************** G = E * F ************** */
    /* ni in r12, nj in r13, nl in r15 */
    /* G in rcx, E in rbp, F in r10 */

    xorq %rax, %rax   /* i = 0 */
.L_G_i:
    cmpq %r12, %rax
    jge .L_G_done

    /* zero row i of G */
    movq %rcx, %rdi   /* row pointer */
    imulq %r15, %rax  /* i*nl */
    addq %rax, %rdi
    xorq %rsi, %rsi   /* j = 0 */
.L_G_zero:
    cmpq %r15, %rsi
    jge .L_G_zero_done
    movq $0, (%rdi,%rsi,8)
    incq %rsi
    jmp .L_G_zero
.L_G_zero_done:
    /* restore i */
    xorq %rdx, %rdx
    movq %r15, %rcx
    divq %rcx
    movq %rax, %rdi   /* save i */

    xorq %rbx, %rbx   /* k = 0 */
.L_G_k:
    cmpq %r13, %rbx
    jge .L_G_k_done

    /* broadcast E[i][k] */
    movq %rbp, %rax
    imulq %r13, %rdi  /* i*nj */
    addq %rbx, %rdi
    vbroadcastsd (%rax,%rdi,8), %ymm0
    /* restore i */
    movq %rdi, %rax
    xorq %rdx, %rdx
    movq %r13, %rcx
    divq %rcx
    movq %rax, %rdi   /* i */

    /* vector part */
    xorq %rcx, %rcx   /* j = 0 */
.L_G_j_vec:
    cmpq %r15, %rcx
    jge .L_G_j_scalar
    leaq 4(%rcx), %rdx
    cmpq %r15, %rdx
    jg .L_G_j_scalar

    /* load F[k][j..j+3] */
    movq %r10, %rax
    imulq %r15, %rbx  /* k*nl */
    addq %rcx, %rbx
    vmovupd (%rax,%rbx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    /* load G[i][j..j+3] */
    movq %rdi, %rax
    imulq %r15, %rax  /* i*nl */
    addq %rcx, %rax
    vmovupd (%rcx,%rax,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)

    /* restore k */
    movq %rbx, %rax
    xorq %rdx, %rdx
    movq %r15, %rcx
    divq %rcx
    movq %rax, %rbx

    addq $4, %rcx
    jmp .L_G_j_vec

.L_G_j_scalar:
.L_G_j_scalar_loop:
    cmpq %r15, %rcx
    jge .L_G_j_done

    /* load F[k][j] */
    movq %r10, %rax
    imulq %r15, %rbx  /* k*nl */
    addq %rcx, %rbx
    movsd (%rax,%rbx,8), %xmm1
    vpermilpd $0, %xmm0, %xmm0
    mulsd %xmm1, %xmm0

    /* add to G[i][j] */
    movq %rdi, %rax
    imulq %r15, %rax  /* i*nl */
    addq %rcx, %rax
    addsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, (%rcx,%rax,8)

    /* restore k */
    movq %rbx, %rax
    xorq %rdx, %rdx
    movq %r15, %rcx
    divq %rcx
    movq %rax, %rbx

    incq %rcx
    jmp .L_G_j_scalar_loop
.L_G_j_done:

    incq %rbx
    jmp .L_G_k
.L_G_k_done:

    incq %rdi
    movq %rdi, %rax
    jmp .L_G_i
.L_G_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
