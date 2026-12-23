.globl mm3
.type mm3, @function
.text

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          /* align */

    /* store sizes and E in callee-saved */
    mov %rdi, %r12        /* ni */
    mov %rsi, %r13        /* nj */
    mov %rdx, %r14        /* nk */
    mov %rcx, %r15        /* nl */
    mov %r8, %rbx         /* nm */
    mov %r9, 0(%rsp)      /* save E in local */

    /* ================== Compute E = A*B ================== */
    /* E is ni x nj */
    mov 0(%rsp), %rbp     /* E */
    xor %rdi, %rdi        /* i = 0 */
.L_E_i:
    /* pE = E + i*nj */
    mov %rdi, %rax
    imul %r13, %rax
    lea (%rbp,%rax,8), %r9

    /* zero row */
    xor %rsi, %rsi
    mov %r13, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .L_E_zero_scalar
    vxorpd %ymm0, %ymm0, %ymm0
.L_E_zero_vec:
    vmovupd %ymm0, (%r9,%rsi,8)
    add $4, %rsi
    dec %rcx
    jnz .L_E_zero_vec
.L_E_zero_scalar:
    cmp %r13, %rsi
    jge .L_E_zero_done
    vxorpd %xmm0, %xmm0, %xmm0
.L_E_zero_scalar_st:
    vmovsd %xmm0, (%r9,%rsi,8)
    inc %rsi
    cmp %r13, %rsi
    jl .L_E_zero_scalar_st
.L_E_zero_done:

    /* k loop */
    /* pA = A + i*nk */
    mov %rdi, %rax
    imul %r14, %rax
    mov 64(%rsp), %r8
    lea (%r8,%rax,8), %r8

    xor %rdx, %rdx        /* k = 0 */
.L_E_k:
    vmovsd (%r8,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* pB = B + k*nj */
    mov %rdx, %rax
    imul %r13, %rax
    mov 72(%rsp), %rcx
    lea (%rcx,%rax,8), %rcx

    xor %rsi, %rsi        /* j = 0 */
    mov %r13, %rax
    shr $2, %rax
    test %rax, %rax
    jz .L_E_vec_done
.L_E_vec:
    vmovupd (%rcx,%rsi,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r9,%rsi,8), %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)
    add $4, %rsi
    dec %rax
    jnz .L_E_vec
.L_E_vec_done:
    cmp %r13, %rsi
    jge .L_E_k_next
.L_E_scalar:
    vmovsd (%rcx,%rsi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%r9,%rsi,8), %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rsi,8)
    inc %rsi
    cmp %r13, %rsi
    jl .L_E_scalar
.L_E_k_next:
    inc %rdx
    cmp %r14, %rdx
    jl .L_E_k
    inc %rdi
    cmp %r12, %rdi
    jl .L_E_i

    /* ================== Compute F = C*D ================== */
    /* F is nj x nl */
    mov 80(%rsp), %rbp    /* F */
    mov 88(%rsp), %r8     /* C */
    mov 96(%rsp), %rcx    /* D */
    xor %rdi, %rdi        /* i = 0 */
.L_F_i:
    mov %rdi, %rax
    imul %r15, %rax
    lea (%rbp,%rax,8), %r9

    /* zero row of F */
    xor %rsi, %rsi
    mov %r15, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .L_F_zero_scalar
    vxorpd %ymm0, %ymm0, %ymm0
.L_F_zero_vec:
    vmovupd %ymm0, (%r9,%rsi,8)
    add $4, %rsi
    dec %rcx
    jnz .L_F_zero_vec
.L_F_zero_scalar:
    cmp %r15, %rsi
    jge .L_F_zero_done
    vxorpd %xmm0, %xmm0, %xmm0
.L_F_zero_scalar_st:
    vmovsd %xmm0, (%r9,%rsi,8)
    inc %rsi
    cmp %r15, %rsi
    jl .L_F_zero_scalar_st
.L_F_zero_done:

    /* k loop over nm */
    mov %rdi, %rax
    imul %rbx, %rax
    mov 88(%rsp), %rcx    /* C */
    lea (%rcx,%rax,8), %rcx
    xor %rdx, %rdx        /* k = 0 */
.L_F_k:
    vmovsd (%rcx,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    mov %rdx, %rax
    imul %r15, %rax
    mov 96(%rsp), %rsi    /* D */
    lea (%rsi,%rax,8), %rsi

    xor %r8, %r8          /* j = 0 */
    mov %r15, %rax
    shr $2, %rax
    test %rax, %rax
    jz .L_F_vec_done
.L_F_vec:
    vmovupd (%rsi,%r8,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r9,%r8,8), %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r8,8)
    add $4, %r8
    dec %rax
    jnz .L_F_vec
.L_F_vec_done:
    cmp %r15, %r8
    jge .L_F_k_next
.L_F_scalar:
    vmovsd (%rsi,%r8,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%r9,%r8,8), %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r8,8)
    inc %r8
    cmp %r15, %r8
    jl .L_F_scalar
.L_F_k_next:
    inc %rdx
    cmp %rbx, %rdx
    jl .L_F_k
    inc %rdi
    cmp %r13, %rdi
    jl .L_F_i

    /* ================== Compute G = E*F ================== */
    /* G is ni x nl, E is ni x nj, F is nj x nl */
    mov 0(%rsp), %rbp    /* E */
    mov 80(%rsp), %rsi   /* F */
    mov 104(%rsp), %r9   /* G */
    xor %rdi, %rdi       /* i = 0 */
.L_G_i:
    /* pG = G + i*nl */
    mov %r9, %rbx        /* keep G base in rbx (we saved nm in rbx, but we no longer need nm after F) */
    mov %rdi, %rax
    imul %r15, %rax
    lea (%rbx,%rax,8), %rcx   /* rcx = pG row */
    /* pE = E + i*nj */
    mov %rbp, %rdx
    mov %rdi, %rax
    imul %r13, %rax
    lea (%rdx,%rax,8), %rdx   /* rdx = pE row */

    /* zero row of G */
    xor %r8, %r8
    mov %r15, %rax
    shr $2, %rax
    test %rax, %rax
    jz .L_G_zero_scalar
    vxorpd %ymm0, %ymm0, %ymm0
.L_G_zero_vec:
    vmovupd %ymm0, (%rcx,%r8,8)
    add $4, %r8
    dec %rax
    jnz .L_G_zero_vec
.L_G_zero_scalar:
    cmp %r15, %r8
    jge .L_G_zero_done
    vxorpd %xmm0, %xmm0, %xmm0
.L_G_zero_scalar_st:
    vmovsd %xmm0, (%rcx,%r8,8)
    inc %r8
    cmp %r15, %r8
    jl .L_G_zero_scalar_st
.L_G_zero_done:

    /* k loop over nj (columns of E, rows of F) */
    xor %r10, %r10       /* k = 0 */
.L_G_k:
    /* a = E[i][k] */
    vmovsd (%rdx,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* pF = F + k*nl */
    mov %r10, %rax
    imul %r15, %rax
    mov 80(%rsp), %rsi   /* F */
    lea (%rsi,%rax,8), %rsi

    xor %r8, %r8         /* j = 0 */
    mov %r15, %rax
    shr $2, %rax
    test %rax, %rax
    jz .L_G_vec_done
.L_G_vec:
    vmovupd (%rsi,%r8,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rcx,%r8,8), %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)
    add $4, %r8
    dec %rax
    jnz .L_G_vec
.L_G_vec_done:
    cmp %r15, %r8
    jge .L_G_k_next
.L_G_scalar:
    vmovsd (%rsi,%r8,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rcx,%r8,8), %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r8,8)
    inc %r8
    cmp %r15, %r8
    jl .L_G_scalar
.L_G_k_next:
    inc %r10
    cmp %r13, %r10
    jl .L_G_k

    inc %rdi
    cmp %r12, %rdi
    jl .L_G_i

    /* epilogue */
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm3, .-mm3
