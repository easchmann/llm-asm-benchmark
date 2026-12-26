.globl mm3
.type mm3, @function

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Arguments in registers */
    mov %rdi, %r12       /* ni */
    mov %rsi, %r13       /* nj */
    mov %rdx, %r14       /* nk */
    mov %rcx, %r15       /* nl */
    mov %r8, %rbx        /* nm */
    mov %r9, %r10        /* E */
    
    /* Stack arguments (after push %rbp) */
    mov 16(%rbp), %r9    /* A */
    mov 24(%rbp), %r8    /* B */
    mov 32(%rbp), %r11   /* F */
    mov 40(%rbp), %rax   /* C */
    mov 48(%rbp), %rcx   /* D */
    mov 56(%rbp), %rdx   /* G */
    
    /* Save C, D, G pointers in callee-saved registers */
    push %rax            /* C on stack at [rsp + 0] */
    push %rcx            /* D on stack at [rsp + 8] */
    push %rdx            /* G on stack at [rsp + 16] */
    
    /* Now: r10=E, r9=A, r8=B, r11=F */
    /* Stack: [rsp+0]=C, [rsp+8]=D, [rsp+16]=G */
    
    /* First phase: E = A * B (ni x nj) */
    xor %rax, %rax       /* i = 0 */
.L_E_i:
    cmp %r12, %rax
    jge .L_E_done
    
    xor %rcx, %rcx       /* j = 0 */
.L_E_j:
    cmp %r13, %rcx
    jge .L_E_i_next
    
    xorpd %xmm0, %xmm0   /* sum */
    xor %rdx, %rdx       /* k = 0 */
.L_E_k:
    cmp %r14, %rdx
    jge .L_E_k_done
    
    /* A[i*nk + k] */
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%r9,%rsi,8), %xmm1
    
    /* B[k*nj + j] */
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd (%r8,%rsi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_E_k
    
.L_E_k_done:
    /* E[i*nj + j] = sum */
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r10,%rsi,8)
    
    inc %rcx
    jmp .L_E_j
    
.L_E_i_next:
    inc %rax
    jmp .L_E_i
    
.L_E_done:
    
    /* Second phase: F = C * D (nj x nl) */
    mov [rsp + 0], %r9   /* C */
    mov [rsp + 8], %r8   /* D */
    
    xor %rax, %rax       /* i = 0 */
.L_F_i:
    cmp %r13, %rax
    jge .L_F_done
    
    xor %rcx, %rcx       /* j = 0 */
.L_F_j:
    cmp %r15, %rcx
    jge .L_F_i_next
    
    xorpd %xmm0, %xmm0   /* sum */
    xor %rdx, %rdx       /* k = 0 */
.L_F_k:
    cmp %rbx, %rdx       /* nm */
    jge .L_F_k_done
    
    /* C[i*nm + k] */
    mov %rax, %rsi
    imul %rbx, %rsi
    add %rdx, %rsi
    movsd (%r9,%rsi,8), %xmm1
    
    /* D[k*nl + j] */
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r8,%rsi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_F_k
    
.L_F_k_done:
    /* F[i*nl + j] = sum */
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r11,%rsi,8)
    
    inc %rcx
    jmp .L_F_j
    
.L_F_i_next:
    inc %rax
    jmp .L_F_i
    
.L_F_done:
    
    /* Third phase: G = E * F (ni x nl) */
    mov [rsp + 16], %r8  /* G */
    
    xor %rax, %rax       /* i = 0 */
.L_G_i:
    cmp %r12, %rax
    jge .L_G_done
    
    xor %rcx, %rcx       /* j = 0 */
.L_G_j:
    cmp %r15, %rcx
    jge .L_G_i_next
    
    xorpd %xmm0, %xmm0   /* sum */
    xor %rdx, %rdx       /* k = 0 */
.L_G_k:
    cmp %r13, %rdx       /* nj */
    jge .L_G_k_done
    
    /* E[i*nj + k] */
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r10,%rsi,8), %xmm1
    
    /* F[k*nl + j] */
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r11,%rsi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_G_k
    
.L_G_k_done:
    /* G[i*nl + j] = sum */
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r8,%rsi,8)
    
    inc %rcx
    jmp .L_G_j
    
.L_G_i_next:
    inc %rax
    jmp .L_G_i
    
.L_G_done:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
