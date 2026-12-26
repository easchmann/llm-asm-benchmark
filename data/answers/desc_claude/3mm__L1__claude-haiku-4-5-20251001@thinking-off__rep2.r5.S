.globl mm3
.type mm3, @function

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Arguments in registers */
    mov %rdi, %r12        /* ni */
    mov %rsi, %r13        /* nj */
    mov %rdx, %r14        /* nk */
    mov %rcx, %r15        /* nl */
    mov %r8, %rbx         /* nm */
    mov %r9, %r10         /* E pointer */
    
    /* Stack arguments */
    mov 16(%rbp), %r11    /* A pointer */
    mov 24(%rbp), %r8     /* B pointer */
    mov 32(%rbp), %rsi    /* F pointer */
    mov 40(%rbp), %rcx    /* C pointer */
    mov 48(%rbp), %rdx    /* D pointer */
    mov 56(%rbp), %r9     /* G pointer */
    
    /* Save C, D pointers on stack since we need rcx, rdx for loop vars */
    mov %rcx, -16(%rbp)   /* C pointer */
    mov %rdx, -24(%rbp)   /* D pointer */
    
    /* First phase: E = A * B (ni x nj) */
    xor %r12d, %r12d      /* i = 0 - use 32-bit for efficiency */
.L_E_i:
    cmp %rdi, %r12d
    jge .L_E_done
    
    xor %r13d, %r13d      /* j = 0 */
.L_E_j:
    cmp %rsi, %r13d
    jge .L_E_i_next
    
    xorpd %xmm0, %xmm0    /* sum */
    xor %r14d, %r14d      /* k = 0 */
.L_E_k:
    cmp %rdx, %r14d
    jge .L_E_k_done
    
    /* A[i*nk + k] */
    mov %r12d, %eax
    imul %edx, %eax       /* eax = i*nk */
    add %r14d, %eax       /* eax = i*nk+k */
    movsd (%r11,%rax,8), %xmm1
    
    /* B[k*nj + j] */
    mov %r14d, %eax
    imul %esi, %eax       /* eax = k*nj */
    add %r13d, %eax       /* eax = k*nj+j */
    movsd (%r8,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14d
    jmp .L_E_k
    
.L_E_k_done:
    /* E[i*nj + j] */
    mov %r12d, %eax
    imul %esi, %eax       /* eax = i*nj */
    add %r13d, %eax       /* eax = i*nj+j */
    movsd %xmm0, (%r10,%rax,8)
    
    inc %r13d
    jmp .L_E_j
    
.L_E_i_next:
    inc %r12d
    jmp .L_E_i
    
.L_E_done:
    
    /* Second phase: F = C * D (nj x nl) */
    xor %r12d, %r12d      /* i = 0 */
.L_F_i:
    cmp %rsi, %r12d
    jge .L_F_done
    
    xor %r13d, %r13d      /* j = 0 */
.L_F_j:
    cmp %rcx, %r13d
    jge .L_F_i_next
    
    xorpd %xmm0, %xmm0    /* sum */
    xor %r14d, %r14d      /* k = 0 */
.L_F_k:
    cmp %r8, %r14d
    jge .L_F_k_done
    
    /* C[i*nm + k] */
    mov %r12d, %eax
    imul %r8d, %eax       /* eax = i*nm */
    add %r14d, %eax       /* eax = i*nm+k */
    mov -16(%rbp), %r11   /* C pointer */
    movsd (%r11,%rax,8), %xmm1
    
    /* D[k*nl + j] */
    mov %r14d, %eax
    imul %ecx, %eax       /* eax = k*nl */
    add %r13d, %eax       /* eax = k*nl+j */
    mov -24(%rbp), %r11   /* D pointer */
    movsd (%r11,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14d
    jmp .L_F_k
    
.L_F_k_done:
    /* F[i*nl + j] */
    mov %r12d, %eax
    imul %ecx, %eax       /* eax = i*nl */
    add %r13d, %eax       /* eax = i*nl+j */
    movsd %xmm0, (%rsi,%rax,8)
    
    inc %r13d
    jmp .L_F_j
    
.L_F_i_next:
    inc %r12d
    jmp .L_F_i
    
.L_F_done:
    
    /* Third phase: G = E * F (ni x nl) */
    xor %r12d, %r12d      /* i = 0 */
.L_G_i:
    cmp %rdi, %r12d
    jge .L_G_done
    
    xor %r13d, %r13d      /* j = 0 */
.L_G_j:
    cmp %rcx, %r13d
    jge .L_G_i_next
    
    xorpd %xmm0, %xmm0    /* sum */
    xor %r14d, %r14d      /* k = 0 */
.L_G_k:
    cmp %rsi, %r14d
    jge .L_G_k_done
    
    /* E[i*nj + k] */
    mov %r12d, %eax
    imul %esi, %eax       /* eax = i*nj */
    add %r14d, %eax       /* eax = i*nj+k */
    movsd (%r10,%rax,8), %xmm1
    
    /* F[k*nl + j] */
    mov %r14d, %eax
    imul %ecx, %eax       /* eax = k*nl */
    add %r13d, %eax       /* eax = k*nl+j */
    movsd (%rsi,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14d
    jmp .L_G_k
    
.L_G_k_done:
    /* G[i*nl + j] */
    mov %r12d, %eax
    imul %ecx, %eax       /* eax = i*nl */
    add %r13d, %eax       /* eax = i*nl+j */
    movsd %xmm0, (%r9,%rax,8)
    
    inc %r13d
    jmp .L_G_j
    
.L_G_i_next:
    inc %r12d
    jmp .L_G_i
    
.L_G_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
