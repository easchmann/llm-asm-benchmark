.global mm3

/* Arguments (System V AMD64 ABI):
   rdi = ni
   rsi = nj
   rdx = nk
   rcx = nl
   r8  = nm
   r9  = E (pointer)
   Stack arguments (at [rsp+8] after function entry, [rsp+16] after push %rbp):
   [rsp+16] = A pointer
   [rsp+24] = B pointer
   [rsp+32] = F pointer
   [rsp+40] = C pointer
   [rsp+48] = D pointer
   [rsp+56] = G pointer
*/

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save all arguments in callee-saved registers and stack */
    mov %rdi, %r12        /* ni */
    mov %rsi, %r13        /* nj */
    mov %rdx, %r14        /* nk */
    mov %rcx, %r15        /* nl */
    mov %r8, %rbx         /* nm */
    mov %r9, %r10         /* E pointer */
    
    mov 16(%rbp), %rax    /* A pointer */
    mov %rax, -8(%rbp)
    mov 24(%rbp), %rax    /* B pointer */
    mov %rax, -16(%rbp)
    mov 32(%rbp), %rax    /* F pointer */
    mov %rax, -24(%rbp)
    mov 40(%rbp), %rax    /* C pointer */
    mov %rax, -32(%rbp)
    mov 48(%rbp), %rax    /* D pointer */
    mov %rax, -40(%rbp)
    mov 56(%rbp), %rax    /* G pointer */
    mov %rax, -48(%rbp)
    
    sub $48, %rsp
    
    /* First: Compute E = A * B (ni x nk) * (nk x nj) = (ni x nj) */
    xor %rcx, %rcx        /* i = 0 */
    mov -8(%rbp), %rax    /* A pointer */
    mov -16(%rbp), %r11   /* B pointer */
    
.loop_e_i:
    cmp %r12, %rcx
    jge .done_e
    
    xor %rdx, %rdx        /* j = 0 */
.loop_e_j:
    cmp %r13, %rdx
    jge .next_e_i
    
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r8d, %r8d        /* k = 0 */
    
.loop_e_k:
    cmp %r14, %r8
    jge .done_e_k
    
    /* A[i*nk + k] */
    mov %rcx, %rsi
    imul %r14, %rsi
    add %r8, %rsi
    movsd (%rax, %rsi, 8), %xmm1
    
    /* B[k*nj + j] */
    mov %r8, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r11, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .loop_e_k
    
.done_e_k:
    /* Store E[i*nj + j] */
    mov %rcx, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r10, %rsi, 8)
    
    inc %rdx
    jmp .loop_e_j
    
.next_e_i:
    inc %rcx
    jmp .loop_e_i
    
.done_e:
    /* Second: Compute F = C * D (nj x nm) * (nm x nl) = (nj x nl) */
    xor %rcx, %rcx        /* i = 0 */
    mov -32(%rbp), %r8    /* C pointer */
    mov -40(%rbp), %r9    /* D pointer */
    mov -24(%rbp), %r11   /* F pointer */
    
.loop_f_i:
    cmp %r13, %rcx
    jge .done_f
    
    xor %rdx, %rdx        /* j = 0 */
.loop_f_j:
    cmp %r15, %rdx
    jge .next_f_i
    
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r12d, %r12d      /* k = 0 */
    
.loop_f_k:
    cmp %rbx, %r12
    jge .done_f_k
    
    /* C[i*nm + k] */
    mov %rcx, %rsi
    imul %rbx, %rsi
    add %r12, %rsi
    movsd (%r8, %rsi, 8), %xmm1
    
    /* D[k*nl + j] */
    mov %r12, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    movsd (%r9, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r12
    jmp .loop_f_k
    
.done_f_k:
    /* Store F[i*nl + j] */
    mov %rcx, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r11, %rsi, 8)
    
    inc %rdx
    jmp .loop_f_j
    
.next_f_i:
    inc %rcx
    jmp .loop_f_i
    
.done_f:
    /* Third: Compute G = E * F (ni x nj) * (nj x nl) = (ni x nl) */
    mov -48(%rbp), %r14   /* G pointer */
    mov -24(%rbp), %r11   /* F pointer */
    
    xor %rcx, %rcx        /* i = 0 */
.loop_g_i:
    cmp %r12, %rcx        /* ni is saved in r12 */
    mov -8(%rbp), %rax    /* reload original r12? no, use saved ni */
    mov 16(%rbp), %rax    /* reload from stack for safety */
    mov %rax, %r12d       /* reload ni */
    cmp %r12, %rcx
    jge .done_g
    
    xor %rdx, %rdx        /* j = 0 */
.loop_g_j:
    cmp %r15, %rdx
    jge .next_g_i
    
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r8d, %r8d        /* k = 0 */
    
.loop_g_k:
    cmp %r13, %r8
    jge .done_g_k
    
    /* E[i*nj + k] */
    mov %rcx, %rsi
    imul %r13, %rsi
    add %r8, %rsi
    movsd (%r10, %rsi, 8), %xmm1
    
    /* F[k*nl + j] */
    mov %r8, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    movsd (%r11, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .loop_g_k
    
.done_g_k:
    /* Store G[i*nl + j] */
    mov %rcx, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r14, %rsi, 8)
    
    inc %rdx
    jmp .loop_g_j
    
.next_g_i:
    inc %rcx
    jmp .loop_g_i
    
.done_g:
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
