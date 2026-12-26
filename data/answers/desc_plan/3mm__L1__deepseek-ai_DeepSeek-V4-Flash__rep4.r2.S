    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $128, %rsp            /* keep stack aligned to 16 and reserve space for temps */

    /* save parameters on stack */
    movq %rdi, 0(%rsp)         /* ni */
    movq %rsi, 8(%rsp)         /* nj */
    movq %rdx, 16(%rsp)        /* nk */
    movq %rcx, 24(%rsp)        /* nl */
    movq %r8,  32(%rsp)        /* nm */
    movq %r9,  40(%rsp)        /* E */

    /* load stack arguments (after pushes, offset changed) */
    movq 136(%rsp), %r10        /* A: 128 pushed + 6*8 regs + 8 ret = 136 */
    movq 144(%rsp), %r11        /* B */
    movq 152(%rsp), %r12        /* F */
    movq 160(%rsp), %r13        /* C */
    movq 168(%rsp), %r14        /* D */
    movq 176(%rsp), %r15        /* G */

    /* save pointers to stack */
    movq %r10, 48(%rsp)        /* A */
    movq %r11, 56(%rsp)        /* B */
    movq %r12, 64(%rsp)        /* F */
    movq %r13, 72(%rsp)        /* C */
    movq %r14, 80(%rsp)        /* D */
    movq %r15, 88(%rsp)        /* G */

    /* ------------------------------------------------------------------ */
    /* Phase 1: Compute E = A * B, A (ni×nk), B (nk×nj) -> E (ni×nj)      */
    /* ------------------------------------------------------------------ */

    /* i = 0 */
    movq $0, %rax
.L1_i_loop:
    movq 0(%rsp), %rbp         /* ni */
    cmpq %rbp, %rax
    jge .L1_done

    /* j = 0 */
    movq $0, %rcx
.L1_j_loop:
    movq 8(%rsp), %rbx         /* nj */
    cmpq %rbx, %rcx
    jge .L1_j_done

    /* Compute E[i][j] = sum_{k=0}^{nk-1} A[i][k]*B[k][j] */
    movq 40(%rsp), %rdi        /* E_base */
    movq 8(%rsp), %rsi         /* nj */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nj */
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r8    /* ptr to E[i][j] */

    /* zero accumulator ymm0 */
    vxorpd %ymm0, %ymm0, %ymm0

    /* k = 0 */
    movq $0, %r9
    movq 16(%rsp), %r10        /* nk */
.L1_k_loop:
    cmpq $4, %r10
    jl .L1_k_tail

    /* Load A[i][k]..A[i][k+3] (contiguous) */
    movq 48(%rsp), %rdi        /* A_base */
    movq 16(%rsp), %rsi        /* nk */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nk */
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r11   /* &A[i][k] */
    vmovupd (%r11), %ymm1

    /* Load B[k][j], B[k+1][j], B[k+2][j], B[k+3][j] via gather */
    movq 56(%rsp), %rdi        /* B_base */
    movq 8(%rsp), %rsi         /* nj */
    shlq $3, %rsi              /* nj*8 = row stride in bytes */

    /* Build index vector: {0, stride, 2*stride, 3*stride} */
    vmovq %rsi, %xmm2
    vpbroadcastq %xmm2, %ymm2   /* stride, stride, stride, stride */
    vmovdqa .L_gather_inc(%rip), %ymm3  /* 0,1,2,3 */
    vpmuludq %ymm3, %ymm2, %ymm4        /* 0,stride,2*stride,3*stride */

    /* base = B_base + j*8 */
    movq %rcx, %rsi
    shlq $3, %rsi
    addq %rdi, %rsi

    /* Gather: ymm6 = [B(k,j), B(k+1,j), B(k+2,j), B(k+3,j)] */
    movl $0x0f, %eax           /* mask: 4 elements */
    kmovw %eax, %k1
    vpgatherqq (%rsi,%ymm4), %ymm6, %ymm1{%k1}

    /* Multiply and add */
    vmulpd %ymm6, %ymm1, %ymm7
    vaddpd %ymm7, %ymm0, %ymm0

    /* k += 4 */
    addq $4, %r9
    subq $4, %r10
    jmp .L1_k_loop

.L1_k_tail:
    /* Scalar remainder */
    movq 16(%rsp), %r10        /* nk */
    subq %r9, %r10             /* remaining = nk - current_k */
.L1_k_tail_loop:
    cmpq $0, %r10
    jle .L1_store

    /* acc += A[i][k]*B[k][j] */
    movq 48(%rsp), %rdi        /* A */
    movq 16(%rsp), %rsi        /* nk */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nk */
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r11
    movsd (%r11), %xmm1

    movq 56(%rsp), %rdi        /* B */
    movq 8(%rsp), %rsi         /* nj */
    movq %r9, %rdx
    imulq %rsi, %rdx           /* k*nj */
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r11
    movsd (%r11), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    decq %r10
    jmp .L1_k_tail_loop

.L1_store:
    /* Store result to E[i][j] */
    vmovupd %ymm0, (%r8)

    incq %rcx               /* j++ */
    jmp .L1_j_loop

.L1_j_done:
    incq %rax               /* i++ */
    jmp .L1_i_loop

.L1_done:

    /* ------------------------------------------------------------------ */
    /* Phase 2: Compute F = C * D, C (nj×nm), D (nm×nl) -> F (nj×nl)      */
    /* ------------------------------------------------------------------ */

    /* i = 0 (over nj) */
    movq $0, %rax
.L2_i_loop:
    movq 8(%rsp), %rbp         /* nj */
    cmpq %rbp, %rax
    jge .L2_done

    /* j = 0 (over nl) */
    movq $0, %rcx
.L2_j_loop:
    movq 24(%rsp), %rbx        /* nl */
    cmpq %rbx, %rcx
    jge .L2_j_done

    /* F[i][j] = sum_{k=0}^{nm-1} C[i][k]*D[k][j] */
    movq 64(%rsp), %rdi        /* F_base */
    movq 24(%rsp), %rsi        /* nl */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nl */
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r8    /* ptr to F[i][j] */

    vxorpd %ymm0, %ymm0, %ymm0

    /* k = 0 */
    movq $0, %r9
    movq 32(%rsp), %r10        /* nm */
.L2_k_loop:
    cmpq $4, %r10
    jl .L2_k_tail

    /* Load C[i][k]..C[i][k+3] (contiguous) */
    movq 72(%rsp), %rdi        /* C_base */
    movq 32(%rsp), %rsi        /* nm */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nm */
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r11   /* &C[i][k] */
    vmovupd (%r11), %ymm1

    /* Load D[k][j], D[k+1][j], D[k+2][j], D[k+3][j] via gather */
    movq 80(%rsp), %rdi        /* D_base */
    movq 24(%rsp), %rsi        /* nl */
    shlq $3, %rsi              /* nl*8 = row stride in bytes */

    vmovq %rsi, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vmovdqa .L_gather_inc(%rip), %ymm3
    vpmuludq %ymm3, %ymm2, %ymm4

    movq %rcx, %rsi
    shlq $3, %rsi
    addq %rdi, %rsi

    movl $0x0f, %eax
    kmovw %eax, %k1
    vpgatherqq (%rsi,%ymm4), %ymm6, %ymm1{%k1}

    vmulpd %ymm6, %ymm1, %ymm7
    vaddpd %ymm7, %ymm0, %ymm0

    addq $4, %r9
    subq $4, %r10
    jmp .L2_k_loop

.L2_k_tail:
    movq 32(%rsp), %r10        /* nm */
    subq %r9, %r10
.L2_k_tail_loop:
    cmpq $0, %r10
    jle .L2_store

    movq 72(%rsp), %rdi        /* C */
    movq 32(%rsp), %rsi        /* nm */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nm */
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r11
    movsd (%r11), %xmm1

    movq 80(%rsp), %rdi        /* D */
    movq 24(%rsp), %rsi        /* nl */
    movq %r9, %rdx
    imulq %rsi, %rdx           /* k*nl */
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r11
    movsd (%r11), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    decq %r10
    jmp .L2_k_tail_loop

.L2_store:
    vmovupd %ymm0, (%r8)

    incq %rcx
    jmp .L2_j_loop

.L2_j_done:
    incq %rax
    jmp .L2_i_loop

.L2_done:

    /* ------------------------------------------------------------------ */
    /* Phase 3: Compute G = E * F, E (ni×nj), F (nj×nl) -> G (ni×nl)      */
    /* ------------------------------------------------------------------ */

    movq $0, %rax
.L3_i_loop:
    movq 0(%rsp), %rbp         /* ni */
    cmpq %rbp, %rax
    jge .L3_done

    movq $0, %rcx
.L3_j_loop:
    movq 24(%rsp), %rbx        /* nl */
    cmpq %rbx, %rcx
    jge .L3_j_done

    movq 88(%rsp), %rdi        /* G_base */
    movq 24(%rsp), %rsi        /* nl */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nl */
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r8    /* ptr to G[i][j] */

    vxorpd %ymm0, %ymm0, %ymm0

    movq $0, %r9
    movq 8(%rsp), %r10         /* nj */
.L3_k_loop:
    cmpq $4, %r10
    jl .L3_k_tail

    movq 40(%rsp), %rdi        /* E_base */
    movq 8(%rsp), %rsi         /* nj */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nj */
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r11   /* &E[i][k] */
    vmovupd (%r11), %ymm1

    movq 64(%rsp), %rdi        /* F_base */
    movq 24(%rsp), %rsi        /* nl */
    shlq $3, %rsi

    vmovq %rsi, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vmovdqa .L_gather_inc(%rip), %ymm3
    vpmuludq %ymm3, %ymm2, %ymm4

    movq %rcx, %rsi
    shlq $3, %rsi
    addq %rdi, %rsi

    movl $0x0f, %eax
    kmovw %eax, %k1
    vpgatherqq (%rsi,%ymm4), %ymm6, %ymm1{%k1}

    vmulpd %ymm6, %ymm1, %ymm7
    vaddpd %ymm7, %ymm0, %ymm0

    addq $4, %r9
    subq $4, %r10
    jmp .L3_k_loop

.L3_k_tail:
    movq 8(%rsp), %r10         /* nj */
    subq %r9, %r10
.L3_k_tail_loop:
    cmpq $0, %r10
    jle .L3_store

    movq 40(%rsp), %rdi        /* E */
    movq 8(%rsp), %rsi         /* nj */
    movq %rax, %rdx
    imulq %rsi, %rdx           /* i*nj */
    addq %r9, %rdx
    leaq (%rdi,%rdx,8), %r11
    movsd (%r11), %xmm1

    movq 64(%rsp), %rdi        /* F */
    movq 24(%rsp), %rsi        /* nl */
    movq %r9, %rdx
    imulq %rsi, %rdx           /* k*nl */
    addq %rcx, %rdx
    leaq (%rdi,%rdx,8), %r11
    movsd (%r11), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    decq %r10
    jmp .L3_k_tail_loop

.L3_store:
    vmovupd %ymm0, (%r8)

    incq %rcx
    jmp .L3_j_loop

.L3_j_done:
    incq %rax
    jmp .L3_i_loop

.L3_done:

    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 32
.L_gather_inc:
    .quad 0, 1, 2, 3
    .size mm3, . - mm3
