/* mm3 implementation for x86-64, AT&T syntax, AVX2 */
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
    subq  $8, %rsp            /* keep stack aligned to 16 */

    /* move stack arguments to callee-saved regs */
    movq  8(%rsp), %r10       /* A  (after pushes, stack offset changes) */
    movq  16(%rsp), %r11      /* B */
    movq  24(%rsp), %r12      /* F */
    movq  32(%rsp), %r13      /* C */
    movq  40(%rsp), %r14      /* D */
    movq  48(%rsp), %r15      /* G */

    /* save arguments that we need later in callee-saved? We already have:
       %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
       They will be overwritten in loops, so save them in callee-saved regs.
    */
    movq %rdi, %rbp           /* ni */
    movq %rsi, %rbx           /* nj */
    /* we still need nk, nl, nm, E, A, B, F, C, D, G later; we'll save them in local stack or use callee-saved */
    /* Since we already pushed 6 regs, we have rbp, rbx, r12-r15 free.
       r12 = F, r13 = C, r14 = D, r15 = G. Need also nk, nl, nm, E, A, B. */
    movq %rdx, -8(%rsp)       /* save nk on stack (temporary) */
    movq %rcx, -16(%rsp)      /* save nl */
    movq %r8,  -24(%rsp)      /* save nm */
    movq %r9,  -32(%rsp)      /* save E */
    movq %r10, -40(%rsp)      /* save A */
    movq %r11, -48(%rsp)      /* save B */

    /* ------------------------------------------------------------------ */
    /* Phase 1: Compute E = A * B, A (ni×nk), B (nk×nj) -> E (ni×nj)      */
    /* ------------------------------------------------------------------ */

    xorl %eax, %eax           /* i = 0 */
.L1_i_loop:
    cmpq %rbp, %rax           /* i < ni? */
    jge .L1_done

    xorl %ecx, %ecx           /* j = 0 */
.L1_j_loop:
    cmpq %rbx, %rcx           /* j < nj? */
    jge .L1_j_done

    /* compute address: E[i][j] = E_base + (i*nj + j)*8 */
    movq -32(%rsp), %rdx      /* E */
    imulq %rbx, %r10          /* i*nj */
    addq %rcx, %r10
    leaq (%rdx,%r10,8), %rdi  /* ptr to E[i][j] */

    /* zero accumulator ymm0 */
    vxorpd %ymm0, %ymm0, %ymm0

    /* k = 0 */
    movq -8(%rsp), %r8        /* nk */
    xorl %r9d, %r9d           /* k = 0 */

.L1_k_loop:
    cmpq $4, %r8
    jl .L1_k_tail             /* if nk < 4, go scalar */

    /* load A[i][k]..A[i][k+3]  (contiguous) */
    movq -40(%rsp), %r10      /* A_base */
    movq -8(%rsp), %r11       /* nk */
    imulq %r11, %rax          /* i*nk */
    addq %r9, %rax            /* i*nk + k */
    leaq (%r10,%rax,8), %rsi  /* &A[i][k] */
    vmovupd (%rsi), %ymm1

    /* load B[k][j], B[k+1][j], B[k+2][j], B[k+3][j] using gather */
    /* index vector: {0,1,2,3} scaled by B stride (nj*8) */
    movq -48(%rsp), %rdx      /* B_base */
    movq %rbx, %rax           /* nj */
    shlq $3, %rax             /* nj*8 */
    movq %rax, %r11
    movq %rax, %r12           /* save stride in temp (r12 = F, but we can reuse since phase1 doesn't need F) */
    movq %r9, %r13            /* save k */
    movq %rcx, %r14           /* save j */
    /* build index vector: {0,1,2,3} * stride */
    vmovdqu .L_gather_idx(%rip), %ymm2
    vpbroadcastq %r11, %ymm3
    vpmullq %ymm3, %ymm2, %ymm4   /* indices in bytes */

    /* base = B_base + j*8 */
    movq %rcx, %rsi
    shlq $3, %rsi
    addq %rdx, %rsi

    /* gather: ymm5 = [B(k+0,j), B(k+1,j), B(k+2,j), B(k+3,j)] */
    vpgatherqq %ymm5, (%rsi,%ymm4), %ymm2
    /* note: vpgatherqq destination is first operand, but we want ymm5 as result.
       Actually AT&T syntax: vpgatherqq (%rsi,%ymm4), %ymm5, %ymm2? Let's check:
       Intel: VPGATHERQQ ymm1, vm64, ymm2
       AT&T: vpgatherqq vm64, ymm2, ymm1
       So we write: vpgatherqq (%rsi,%ymm4), %ymm2, %ymm5
    */
    vpgatherqq (%rsi,%ymm4), %ymm2, %ymm5

    /* multiply and add */
    vmulpd %ymm5, %ymm1, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    /* k += 4 */
    addq $4, %r9
    subq $4, %r8
    jmp .L1_k_loop

.L1_k_tail:
    /* scalar remainder (rk < 4) */
    movq -8(%rsp), %r8        /* nk */
.L1_k_tail_loop:
    cmpq $0, %r8
    jle .L1_store

    /* acc += A[i][k]*B[k][j] */
    movq -40(%rsp), %r10      /* A */
    movq -8(%rsp), %r11       /* nk */
    imulq %r11, %rax          /* i*nk */
    addq %r9, %rax
    leaq (%r10,%rax,8), %rsi
    movsd (%rsi), %xmm1

    movq -48(%rsp), %rdx      /* B */
    imulq %rbx, %r9           /* k*nj */
    addq %rcx, %r9            /* +j */
    leaq (%rdx,%r9,8), %rsi
    movsd (%rsi), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    decq %r8
    jmp .L1_k_tail_loop

.L1_store:
    /* store result to E[i][j] */
    vmovupd %ymm0, (%rdi)   /* store full ymm, but if we did scalar tail it's still in ymm0 */
    /* Note: if we used scalar tail, the upper lanes of ymm0 are zero because we zeroed at start,
       and we only added to xmm0. That is fine. */

    incq %rcx               /* j++ */
    jmp .L1_j_loop

.L1_j_done:
    incq %rax               /* i++ */
    jmp .L1_i_loop

.L1_done:
    /* ------------------------------------------------------------------ */
    /* Phase 2: Compute F = C * D, C (nj×nm), D (nm×nl) -> F (nj×nl)       */
    /* ------------------------------------------------------------------ */
    /* F is in %r12 (saved earlier) but we may overwrite r12 in loops, so save again? We already have F in r12.
       We will use r13=C, r14=D. Need nl = -16(%rsp), nm = -24(%rsp), nj = %rbx, nl = -16(%rsp).
       We also need E from -32(%rsp) for phase3, but F is separate.
    */

    /* i = 0 (over nj) */
    xorl %eax, %eax
.L2_i_loop:
    cmpq %rbx, %rax          /* i < nj? */
    jge .L2_done

    /* j = 0 (over nl) */
    xorl %ecx, %ecx
.L2_j_loop:
    movq -16(%rsp), %r8      /* nl */
    cmpq %r8, %rcx
    jge .L2_j_done

    /* F[i][j] = C[i][0..nm-1] * D[0..nm-1][j] */
    movq %r12, %rdx          /* F_base */
    imulq %r8, %rax          /* i*nl */
    addq %rcx, %rax
    leaq (%rdx,%rax,8), %rdi /* &F[i][j] */

    vxorpd %ymm0, %ymm0, %ymm0

    /* k = 0, nm = -24(%rsp) */
    movq -24(%rsp), %r8      /* nm */
    xorl %r9d, %r9d

.L2_k_loop:
    cmpq $4, %r8
    jl .L2_k_tail

    /* load C[i][k]..C[i][k+3] contiguous */
    movq %r13, %r10          /* C_base */
    movq -24(%rsp), %r11     /* nm */
    imulq %r11, %rax          /* i*nm */
    addq %r9, %rax
    leaq (%r10,%rax,8), %rsi
    vmovupd (%rsi), %ymm1

    /* gather D[k][j], D[k+1][j], D[k+2][j], D[k+3][j] */
    movq %r14, %rdx          /* D_base */
    movq -16(%rsp), %r11     /* nl */
    shlq $3, %r11            /* nl*8 */
    movq %r11, %r12          /* use r12 as temp */
    movq %r9, %r13           /* save k */
    movq %rcx, %r14          /* save j */

    vmovdqu .L_gather_idx(%rip), %ymm2
    vpbroadcastq %r11, %ymm3
    vpmullq %ymm3, %ymm2, %ymm4

    /* base = D_base + j*8 */
    movq %rcx, %rsi
    shlq $3, %rsi
    addq %rdx, %rsi

    vpgatherqq (%rsi,%ymm4), %ymm2, %ymm5

    vmulpd %ymm5, %ymm1, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    addq $4, %r9
    subq $4, %r8
    jmp .L2_k_loop

.L2_k_tail:
    /* scalar remainder */
    movq -24(%rsp), %r8
.L2_k_tail_loop:
    cmpq $0, %r8
    jle .L2_store

    movq %r13, %r10
    movq -24(%rsp), %r11
    imulq %r11, %rax          /* i*nm */
    addq %r9, %rax
    leaq (%r13,%rax,8), %rsi  /* C[i][k] */
    movsd (%rsi), %xmm1

    movq %r14, %rdx
    movq -16(%rsp), %r11
    imulq %r11, %r9           /* k*nl */
    addq %rcx, %r9
    leaq (%rdx,%r9,8), %rsi
    movsd (%rsi), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    decq %r8
    jmp .L2_k_tail_loop

.L2_store:
    vmovupd %ymm0, (%rdi)
    incq %rcx
    jmp .L2_j_loop

.L2_j_done:
    incq %rax
    jmp .L2_i_loop

.L2_done:

    /* ------------------------------------------------------------------ */
    /* Phase 3: Compute G = E * F, E (ni×nj), F (nj×nl) -> G (ni×nl)      */
    /* ------------------------------------------------------------------ */

    /* restore original parameters from stack */
    movq -32(%rsp), %r10      /* E */
    movq %r12, %r11           /* F (but r12 was used as temp in phase2, so reload F from stack slot) */
    movq 24(%rsp), %r12       /* reload F from original stack offset (after pushes) */
    movq %r15, %r13           /* G */
    movq %rbp, %rax           /* ni */
    movq %rbx, %rbx           /* nj */
    movq -16(%rsp), %rcx      /* nl */

    /* i loop over ni */
    xorl %r14d, %r14d         /* i = 0 */
.L3_i_loop:
    cmpq %rbp, %r14
    jge .L3_done

    /* j loop over nl */
    xorl %r15d, %r15d         /* j = 0 */
.L3_j_loop:
    cmpq %rcx, %r15
    jge .L3_j_done

    /* G[i][j] = sum_{k=0}^{nj-1} E[i][k]*F[k][j] */
    movq %r13, %rdx           /* G_base */
    imulq %rcx, %r14          /* i*nl */
    addq %r15, %r14
    leaq (%rdx,%r14,8), %rdi

    vxorpd %ymm0, %ymm0, %ymm0

    /* k loop over nj */
    movq %rbx, %r8            /* nj */
    xorl %r9d, %r9d           /* k = 0 */

.L3_k_loop:
    cmpq $4, %r8
    jl .L3_k_tail

    /* load E[i][k]..E[i][k+3] contiguous */
    movq %r10, %rax           /* E_base */
    imulq %rbx, %r14          /* i*nj */
    addq %r9, %r14
    leaq (%rax,%r14,8), %rsi
    vmovupd (%rsi), %ymm1

    /* gather F[k][j], F[k+1][j], F[k+2][j], F[k+3][j] */
    movq %r12, %rdx           /* F_base */
    movq %rcx, %r11           /* nl */
    shlq $3, %r11             /* nl*8 */
    movq %r11, %r12           /* temp */
    movq %r9, %r13            /* save k */
    movq %r15, %r14           /* save j */

    vmovdqu .L_gather_idx(%rip), %ymm2
    vpbroadcastq %r11, %ymm3
    vpmullq %ymm3, %ymm2, %ymm4

    /* base = F_base + j*8 */
    movq %r15, %rsi
    shlq $3, %rsi
    addq %rdx, %rsi

    vpgatherqq (%rsi,%ymm4), %ymm2, %ymm5

    vmulpd %ymm5, %ymm1, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    addq $4, %r9
    subq $4, %r8
    jmp .L3_k_loop

.L3_k_tail:
    movq %rbx, %r8
.L3_k_tail_loop:
    cmpq $0, %r8
    jle .L3_store

    movq %r10, %rax
    imulq %rbx, %r14
    addq %r9, %r14
    leaq (%rax,%r14,8), %rsi
    movsd (%rsi), %xmm1

    movq %r12, %rdx
    movq %rcx, %r11
    imulq %r11, %r9
    addq %r15, %r9
    leaq (%rdx,%r9,8), %rsi
    movsd (%rsi), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    decq %r8
    jmp .L3_k_tail_loop

.L3_store:
    vmovupd %ymm0, (%rdi)
    incq %r15
    jmp .L3_j_loop

.L3_j_done:
    incq %r14
    jmp .L3_i_loop

.L3_done:

    /* clean up and return */
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 32
.L_gather_idx:
    .quad 0, 1, 2, 3
    .size mm3, .-mm3
