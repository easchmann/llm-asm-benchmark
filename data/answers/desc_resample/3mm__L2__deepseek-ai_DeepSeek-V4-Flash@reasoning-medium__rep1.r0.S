    .text
    .globl mm3
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp

    /* Save register arguments */
    movq %rdi, 0(%rsp)   /* ni */
    movq %rsi, 8(%rsp)   /* nj */
    movq %rdx, 16(%rsp)  /* nk */
    movq %rcx, 24(%rsp)  /* nl */
    movq %r8, 32(%rsp)   /* nm */
    movq %r9, 40(%rsp)   /* E */

    /* Load stack arguments */
    movq 152(%rsp), %rax
    movq %rax, 48(%rsp)  /* A */
    movq 160(%rsp), %rax
    movq %rax, 56(%rsp)  /* B */
    movq 168(%rsp), %rax
    movq %rax, 64(%rsp)  /* F */
    movq 176(%rsp), %rax
    movq %rax, 72(%rsp)  /* C */
    movq 184(%rsp), %rax
    movq %rax, 80(%rsp)  /* D */
    movq 192(%rsp), %rax
    movq %rax, 88(%rsp)  /* G */

    /* =================  E = A * B  ================= */
    movq 48(%rsp), %rax   /* A */
    movq 56(%rsp), %rcx   /* B */
    movq 40(%rsp), %rsi   /* E */

    movq 0(%rsp), %r12    /* ni */
    movq 8(%rsp), %r13    /* nj */
    movq 16(%rsp), %r14   /* nk */

    /* precompute vector count and remainder for nj */
    movq %r13, %r15
    shrq $2, %r15         /* vec_count = nj / 4 */

    /* i loop */
    xorl %edi, %edi
.L_E_i:
    cmpq %r12, %rdi
    jge .L_E_done

    /* Z_row = E + i*nj */
    movq %rdi, %r8
    imulq %r13, %r8
    leaq (%rsi,%r8,8), %r10

    /* X_row = A + i*nk */
    movq %rdi, %r8
    imulq %r14, %r8
    leaq (%rax,%r8,8), %r11

    /* zero Z_row */
    movq %r10, %r9
    xorl %ecx, %ecx
.L_E_zero:
    cmpq %r13, %rcx
    jge .L_E_zero_end
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r9
    incq %rcx
    jmp .L_E_zero
.L_E_zero_end:

    /* k loop */
    xorl %esi, %esi
.L_E_k:
    cmpq %r14, %rsi
    jge .L_E_next_i

    /* a = A[i*nk + k] */
    movsd (%r11,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Y_row = B + k*nj */
    movq %rsi, %r8
    imulq %r13, %r8
    leaq (%rcx,%r8,8), %r8

    /* vector loop over j */
    xorl %edx, %edx
.L_E_vec:
    cmpq %r15, %rdx
    jge .L_E_vec_done
    movq %rdx, %r9
    shlq $5, %r9
    vmovupd (%r8,%r9), %ymm1
    vmovupd (%r10,%r9), %ymm2
    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r10,%r9)
    incq %rdx
    jmp .L_E_vec
.L_E_vec_done:

    /* scalar remainder */
    movq %r13, %rax
    andq $3, %rax
    movq %r15, %r9
    shlq $2, %r9          /* start index = vec_count*4 */
    xorl %ecx, %ecx
.L_E_rem:
    cmpq %rax, %rcx
    jge .L_E_rem_done
    leaq (%r9,%rcx,1), %rdx
    movsd (%r8,%rdx,8), %xmm1
    movsd (%r10,%rdx,8), %xmm2
    vmulsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    movsd %xmm2, (%r10,%rdx,8)
    incq %rcx
    jmp .L_E_rem
.L_E_rem_done:

    incq %rsi
    jmp .L_E_k
.L_E_next_i:
    incq %rdi
    jmp .L_E_i
.L_E_done:

    /* =================  F = C * D  ================= */
    movq 72(%rsp), %rax   /* C */
    movq 80(%rsp), %rcx   /* D */
    movq 64(%rsp), %rsi   /* F */

    movq 8(%rsp), %r12    /* nj */
    movq 24(%rsp), %r13   /* nl */
    movq 32(%rsp), %r14   /* nm */

    movq %r13, %r15
    shrq $2, %r15         /* vec_count = nl / 4 */

    xorl %edi, %edi
.L_F_i:
    cmpq %r12, %rdi
    jge .L_F_done

    movq %rdi, %r8
    imulq %r13, %r8
    leaq (%rsi,%r8,8), %r10   /* Z_row = F + i*nl */

    movq %rdi, %r8
    imulq %r14, %r8
    leaq (%rax,%r8,8), %r11   /* X_row = C + i*nm */

    /* zero Z_row */
    movq %r10, %r9
    xorl %ecx, %ecx
.L_F_zero:
    cmpq %r13, %rcx
    jge .L_F_zero_end
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r9
    incq %rcx
    jmp .L_F_zero
.L_F_zero_end:

    xorl %esi, %esi
.L_F_k:
    cmpq %r14, %rsi
    jge .L_F_next_i

    movsd (%r11,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %rsi, %r8
    imulq %r13, %r8
    leaq (%rcx,%r8,8), %r8   /* Y_row = D + k*nl */

    /* vector loop */
    xorl %edx, %edx
.L_F_vec:
    cmpq %r15, %rdx
    jge .L_F_vec_done
    movq %rdx, %r9
    shlq $5, %r9
    vmovupd (%r8,%r9), %ymm1
    vmovupd (%r10,%r9), %ymm2
    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r10,%r9)
    incq %rdx
    jmp .L_F_vec
.L_F_vec_done:

    /* scalar remainder */
    movq %r13, %rax
    andq $3, %rax
    movq %r15, %r9
    shlq $2, %r9
    xorl %ecx, %ecx
.L_F_rem:
    cmpq %rax, %rcx
    jge .L_F_rem_done
    leaq (%r9,%rcx,1), %rdx
    movsd (%r8,%rdx,8), %xmm1
    movsd (%r10,%rdx,8), %xmm2
    vmulsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    movsd %xmm2, (%r10,%rdx,8)
    incq %rcx
    jmp .L_F_rem
.L_F_rem_done:

    incq %rsi
    jmp .L_F_k
.L_F_next_i:
    incq %rdi
    jmp .L_F_i
.L_F_done:

    /* =================  G = E * F  ================= */
    movq 40(%rsp), %rax   /* E */
    movq 64(%rsp), %rcx   /* F */
    movq 88(%rsp), %rsi   /* G */

    movq 0(%rsp), %r12    /* ni */
    movq 24(%rsp), %r13   /* nl */
    movq 8(%rsp), %r14    /* nj */

    movq %r13, %r15
    shrq $2, %r15         /* vec_count = nl / 4 */

    xorl %edi, %edi
.L_G_i:
    cmpq %r12, %rdi
    jge .L_G_done

    movq %rdi, %r8
    imulq %r13, %r8
    leaq (%rsi,%r8,8), %r10   /* Z_row = G + i*nl */

    movq %rdi, %r8
    imulq %r14, %r8
    leaq (%rax,%r8,8), %r11   /* X_row = E + i*nj */

    /* zero Z_row */
    movq %r10, %r9
    xorl %ecx, %ecx
.L_G_zero:
    cmpq %r13, %rcx
    jge .L_G_zero_end
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r9
    incq %rcx
    jmp .L_G_zero
.L_G_zero_end:

    xorl %esi, %esi
.L_G_k:
    cmpq %r14, %rsi
    jge .L_G_next_i

    movsd (%r11,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %rsi, %r8
    imulq %r13, %r8
    leaq (%rcx,%r8,8), %r8   /* Y_row = F + k*nl */

    /* vector loop */
    xorl %edx, %edx
.L_G_vec:
    cmpq %r15, %rdx
    jge .L_G_vec_done
    movq %rdx, %r9
    shlq $5, %r9
    vmovupd (%r8,%r9), %ymm1
    vmovupd (%r10,%r9), %ymm2
    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r10,%r9)
    incq %rdx
    jmp .L_G_vec
.L_G_vec_done:

    /* scalar remainder */
    movq %r13, %rax
    andq $3, %rax
    movq %r15, %r9
    shlq $2, %r9
    xorl %ecx, %ecx
.L_G_rem:
    cmpq %rax, %rcx
    jge .L_G_rem_done
    leaq (%r9,%rcx,1), %rdx
    movsd (%r8,%rdx,8), %xmm1
    movsd (%r10,%rdx,8), %xmm2
    vmulsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    movsd %xmm2, (%r10,%rdx,8)
    incq %rcx
    jmp .L_G_rem
.L_G_rem_done:

    incq %rsi
    jmp .L_G_k
.L_G_next_i:
    incq %rdi
    jmp .L_G_i
.L_G_done:

    /* Epilogue */
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
