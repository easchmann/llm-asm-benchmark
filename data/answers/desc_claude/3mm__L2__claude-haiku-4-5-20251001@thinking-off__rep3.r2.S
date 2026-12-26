.globl mm3
.type mm3, @function

mm3:
    /* Save non-volatile registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Arguments already in registers */
    mov %rdi, %r12        /* r12 = ni */
    mov %rsi, %r13        /* r13 = nj */
    mov %rdx, %r14        /* r14 = nk */
    mov %rcx, %r15        /* r15 = nl */
    mov %r8, %rbx         /* rbx = nm */
    mov %r9, %rax         /* rax = E (pointer) */
    
    /* Load remaining pointers from stack (after 5 pushes, offsets shift by 40) */
    mov 40(%rsp), %r10    /* r10 = A */
    mov 48(%rsp), %r11    /* r11 = B */
    mov 56(%rsp), %r8     /* r8 = F (pointer) */
    mov 64(%rsp), %r9     /* r9 = C (pointer) */
    mov 72(%rsp), %rcx    /* rcx = D (pointer) */
    mov 80(%rsp), %rdx    /* rdx = G (pointer) */
    
    /* Save D and G pointers on stack for later */
    push %rcx              /* D pointer */
    push %rdx              /* G pointer */
    
    /* Step 1: Compute E = A * B (ni x nj matrix)
     * rax = E, r10 = A, r11 = B
     * r12 = ni, r13 = nj, r14 = nk
     */
    xor %rcx, %rcx        /* i = 0 */
.L_outer_ab:
    cmp %r12, %rcx        /* i < ni? */
    jge .L_done_ab
    
    xor %rdx, %rdx        /* j = 0 */
.L_inner_ab:
    cmp %r13, %rdx        /* j < nj? */
    jge .L_next_i_ab
    
    xorpd %xmm0, %xmm0   /* sum = 0 */
    xor %rsi, %rsi        /* k = 0 */
    
.L_sum_ab:
    cmp %r14, %rsi        /* k < nk? */
    jge .L_store_ab
    
    /* A[i*nk + k] */
    mov %rcx, %rdi
    imul %r14, %rdi
    add %rsi, %rdi
    movsd (%r10,%rdi,8), %xmm1
    
    /* B[k*nj + j] */
    mov %rsi, %rdi
    imul %r13, %rdi
    add %rdx, %rdi
    movsd (%r11,%rdi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rsi
    jmp .L_sum_ab
    
.L_store_ab:
    /* E[i*nj + j] = sum */
    mov %rcx, %rdi
    imul %r13, %rdi
    add %rdx, %rdi
    movsd %xmm0, (%rax,%rdi,8)
    
    inc %rdx
    jmp .L_inner_ab
    
.L_next_i_ab:
    inc %rcx
    jmp .L_outer_ab
    
.L_done_ab:
    /* Step 2: Compute F = C * D (nj x nl matrix)
     * r8 = F, r9 = C, D is at 8(%rsp)
     * r13 = nj, r15 = nl, rbx = nm
     */
    mov 8(%rsp), %rcx     /* rcx = D pointer */
    
    xor %r10, %r10        /* i = 0 */
.L_outer_cd:
    cmp %r13, %r10        /* i < nj? */
    jge .L_done_cd
    
    xor %rdx, %rdx        /* j = 0 */
.L_inner_cd:
    cmp %r15, %rdx        /* j < nl? */
    jge .L_next_i_cd
    
    xorpd %xmm0, %xmm0   /* sum = 0 */
    xor %rsi, %rsi        /* k = 0 */
    
.L_sum_cd:
    cmp %rbx, %rsi        /* k < nm? */
    jge .L_store_cd
    
    /* C[i*nm + k] */
    mov %r10, %rdi
    imul %rbx, %rdi
    add %rsi, %rdi
    movsd (%r9,%rdi,8), %xmm1
    
    /* D[k*nl + j] */
    mov %rsi, %rdi
    imul %r15, %rdi
    add %rdx, %rdi
    movsd (%rcx,%rdi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rsi
    jmp .L_sum_cd
    
.L_store_cd:
    /* F[i*nl + j] = sum */
    mov %r10, %rdi
    imul %r15, %rdi
    add %rdx, %rdi
    movsd %xmm0, (%r8,%rdi,8)
    
    inc %rdx
    jmp .L_inner_cd
    
.L_next_i_cd:
    inc %r10
    jmp .L_outer_cd
    
.L_done_cd:
    /* Step 3: Compute G = E * F (ni x nl matrix)
     * rax = E, r8 = F, G is at (%rsp)
     * r12 = ni, r13 = nj, r15 = nl
     */
    mov (%rsp), %r10      /* r10 = G pointer */
    
    xor %rcx, %rcx        /* i = 0 */
.L_outer_ef:
    cmp %r12, %rcx        /* i < ni? */
    jge .L_done_ef
    
    xor %rdx, %rdx        /* j = 0 */
.L_inner_ef:
    cmp %r15, %rdx        /* j < nl? */
    jge .L_next_i_ef
    
    xorpd %xmm0, %xmm0   /* sum = 0 */
    xor %rsi, %rsi        /* k = 0 */
    
.L_sum_ef:
    cmp %r13, %rsi        /* k < nj? */
    jge .L_store_ef
    
    /* E[i*nj + k] */
    mov %rcx, %rdi
    imul %r13, %rdi
    add %rsi, %rdi
    movsd (%rax,%rdi,8), %xmm1
    
    /* F[k*nl + j] */
    mov %rsi, %rdi
    imul %r15, %rdi
    add %rdx, %rdi
    movsd (%r8,%rdi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rsi
    jmp .L_sum_ef
    
.L_store_ef:
    /* G[i*nl + j] = sum */
    mov %rcx, %rdi
    imul %r15, %rdi
    add %rdx, %rdi
    movsd %xmm0, (%r10,%rdi,8)
    
    inc %rdx
    jmp .L_inner_ef
    
.L_next_i_ef:
    inc %rcx
    jmp .L_outer_ef
    
.L_done_ef:
    add $16, %rsp          /* Clean up pushed D and G */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
