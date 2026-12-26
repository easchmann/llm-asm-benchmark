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
    sub $8, %rsp          /* Align stack to 16 bytes before call (none here, but good practice) */
    
    /* Arguments in registers */
    mov %rdi, %r12        /* ni */
    mov %rsi, %r13        /* nj */
    mov %rdx, %r14        /* nk */
    mov %rcx, %r15        /* nl */
    mov %r8, %rbx         /* nm */
    mov %r9, %r10         /* E pointer */
    
    /* Stack arguments (relative to rbp after push) */
    mov 16(%rbp), %rsi    /* A */
    mov 24(%rbp), %rcx    /* B */
    mov 32(%rbp), %r11    /* F */
    mov 40(%rbp), %rax    /* C */
    mov 48(%rbp), %rdx    /* D */
    mov 56(%rbp), %r9     /* G */
    
    /* Save A, B, C, D, G in registers that won't be clobbered */
    /* rsi=A, rcx=B, r11=F, rax=C, rdx=D, r9=G */
    
    /* First phase: E = A * B (ni x nj) */
    xor %r8, %r8          /* i = 0 */
.L_E_i:
    cmp %r12, %r8
    jge .L_E_done
    
    xor %r8d, %r8d        /* j = 0 */
    mov %r8, %r8          /* Clear upper bits - need new register */
    
    xor %r8, %r8          /* Reset, use different var */
    xor %rcx, %rcx        /* j = 0 */
.L_E_j:
    cmp %r13, %rcx
    jge .L_E_i_next
    
    xorpd %xmm0, %xmm0    /* sum */
    xor %rdx, %rdx        /* k = 0 */
.L_E_k:
    cmp %r14, %rdx
    jge .L_E_k_done
    
    /* A[i*nk + k] at rsi */
    mov %r8, %rax
    imul %r14, %rax
    add %rdx, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    /* B[k*nj + j] - B is at 24(%rbp) */
    mov %rdx, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd 24(%rbp)(%rax,%rax,0), %xmm2
    mov 24(%rbp), %r9     /* reload B pointer */
    movsd (%r9,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_E_k
    
.L_E_k_done:
    /* E[i*nj + j] */
    mov %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd %xmm0, (%r10,%rax,8)
    
    inc %rcx
    jmp .L_E_j
    
.L_E_i_next:
    inc %r8
    jmp .L_E_i
    
.L_E_done:
    
    /* Second phase: F = C * D (nj x nl) */
    xor %r8, %r8          /* i = 0 */
.L_F_i:
    cmp %r13, %r8
    jge .L_F_done
    
    xor %rcx, %rcx        /* j = 0 */
.L_F_j:
    cmp %r15, %rcx
    jge .L_F_i_next
    
    xorpd %xmm0, %xmm0    /* sum */
    xor %rdx, %rdx        /* k = 0 */
.L_F_k:
    cmp %rbx, %rdx
    jge .L_F_k_done
    
    /* C[i*nm + k] */
    mov %r8, %rax
    imul %rbx, %rax
    add %rdx, %rax
    mov 40(%rbp), %r9     /* C pointer */
    movsd (%r9,%rax,8), %xmm1
    
    /* D[k*nl + j] */
    mov %rdx, %rax
    imul %r15, %rax
    add %rcx, %rax
    mov 48(%rbp), %r9     /* D pointer */
    movsd (%r9,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_F_k
    
.L_F_k_done:
    /* F[i*nl + j] */
    mov %r8, %rax
    imul %r15, %rax
    add %rcx, %rax
    movsd %xmm0, (%r11,%rax,8)
    
    inc %rcx
    jmp .L_F_j
    
.L_F_i_next:
    inc %r8
    jmp .L_F_i
    
.L_F_done:
    
    /* Third phase: G = E * F (ni x nl) */
    mov 56(%rbp), %r9     /* G pointer */
    
    xor %r8, %r8          /* i = 0 */
.L_G_i:
    cmp %r12, %r8
    jge .L_G_done
    
    xor %rcx, %rcx        /* j = 0 */
.L_G_j:
    cmp %r15, %rcx
    jge .L_G_i_next
    
    xorpd %xmm0, %xmm0    /* sum */
    xor %rdx, %rdx        /* k = 0 */
.L_G_k:
    cmp %r13, %rdx
    jge .L_G_k_done
    
    /* E[i*nj + k] */
    mov %r8, %rax
    imul %r13, %rax
    add %rdx, %rax
    movsd (%r10,%rax,8), %xmm1
    
    /* F[k*nl + j] */
    mov %rdx, %rax
    imul %r15, %rax
    add %rcx, %rax
    movsd (%r11,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_G_k
    
.L_G_k_done:
    /* G[i*nl + j] */
    mov %r8, %rax
    imul %r15, %rax
    add %rcx, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    inc %rcx
    jmp .L_G_j
    
.L_G_i_next:
    inc %r8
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
