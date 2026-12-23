.global mm3

/* Arguments (System V AMD64 ABI):
   rdi = ni
   rsi = nj
   rdx = nk
   rcx = nl
   r8  = nm
   r9  = E (pointer)
   Stack arguments (at [rsp+8] after function entry):
   [rsp+8] = A pointer
   [rsp+16] = B pointer
   [rsp+24] = F pointer
   [rsp+32] = C pointer
   [rsp+40] = D pointer
   [rsp+48] = G pointer
*/

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $48, %rsp
    
    /* Save all arguments in memory locations (not callee-saved registers) */
    mov %rdi, -56(%rbp)   /* ni */
    mov %rsi, -64(%rbp)   /* nj */
    mov %rdx, -72(%rbp)   /* nk */
    mov %rcx, -80(%rbp)   /* nl */
    mov %r8, -88(%rbp)    /* nm */
    mov %r9, -96(%rbp)    /* E pointer */
    
    /* Load stack pointers and save them */
    mov 16(%rbp), %rax    /* A pointer */
    mov %rax, -104(%rbp)
    mov 24(%rbp), %rax    /* B pointer */
    mov %rax, -112(%rbp)
    mov 32(%rbp), %rax    /* F pointer */
    mov %rax, -120(%rbp)
    mov 40(%rbp), %rax    /* C pointer */
    mov %rax, -128(%rbp)
    mov 48(%rbp), %rax    /* D pointer */
    mov %rax, -136(%rbp)
    mov 56(%rbp), %rax    /* G pointer */
    mov %rax, -144(%rbp)
    
    /* First: Compute E = A * B (ni x nk) * (nk x nj) = (ni x nj) */
    xor %r12, %r12        /* i = 0 */
    mov -104(%rbp), %r8   /* A pointer */
    mov -112(%rbp), %r9   /* B pointer */
    mov -96(%rbp), %r10   /* E pointer */
    
.loop_e_i:
    cmp -56(%rbp), %r12
    jge .done_e
    
    xor %r13, %r13        /* j = 0 */
.loop_e_j:
    cmp -64(%rbp), %r13
    jge .next_e_i
    
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r14, %r14        /* k = 0 */
    
.loop_e_k:
    cmp -72(%rbp), %r14
    jge .done_e_k
    
    /* A[i*nk + k] */
    mov %r12, %rax
    imul -72(%rbp), %rax
    add %r14, %rax
    movsd (%r8, %rax, 8), %xmm1
    
    /* B[k*nj + j] */
    mov %r14, %rax
    imul -64(%rbp), %rax
    add %r13, %rax
    movsd (%r9, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp .loop_e_k
    
.done_e_k:
    /* Store E[i*nj + j] */
    mov %r12, %rax
    imul -64(%rbp), %rax
    add %r13, %rax
    movsd %xmm0, (%r10, %rax, 8)
    
    inc %r13
    jmp .loop_e_j
    
.next_e_i:
    inc %r12
    jmp .loop_e_i
    
.done_e:
    /* Second: Compute F = C * D (nj x nm) * (nm x nl) = (nj x nl) */
    xor %r12, %r12        /* i = 0 */
    mov -128(%rbp), %r8   /* C pointer */
    mov -136(%rbp), %r9   /* D pointer */
    mov -120(%rbp), %r11  /* F pointer */
    
.loop_f_i:
    cmp -64(%rbp), %r12
    jge .done_f
    
    xor %r13, %r13        /* j = 0 */
.loop_f_j:
    cmp -80(%rbp), %r13
    jge .next_f_i
    
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r14, %r14        /* k = 0 */
    
.loop_f_k:
    cmp -88(%rbp), %r14
    jge .done_f_k
    
    /* C[i*nm + k] */
    mov %r12, %rax
    imul -88(%rbp), %rax
    add %r14, %rax
    movsd (%r8, %rax, 8), %xmm1
    
    /* D[k*nl + j] */
    mov %r14, %rax
    imul -80(%rbp), %rax
    add %r13, %rax
    movsd (%r9, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp .loop_f_k
    
.done_f_k:
    /* Store F[i*nl + j] */
    mov %r12, %rax
    imul -80(%rbp), %rax
    add %r13, %rax
    movsd %xmm0, (%r11, %rax, 8)
    
    inc %r13
    jmp .loop_f_j
    
.next_f_i:
    inc %r12
    jmp .loop_f_i
    
.done_f:
    /* Third: Compute G = E * F (ni x nj) * (nj x nl) = (ni x nl) */
    mov -144(%rbp), %r15  /* G pointer */
    mov -120(%rbp), %r11  /* F pointer */
    mov -96(%rbp), %r10   /* E pointer */
    
    xor %r12, %r12        /* i = 0 */
.loop_g_i:
    cmp -56(%rbp), %r12
    jge .done_g
    
    xor %r13, %r13        /* j = 0 */
.loop_g_j:
    cmp -80(%rbp), %r13
    jge .next_g_i
    
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r14, %r14        /* k = 0 */
    
.loop_g_k:
    cmp -64(%rbp), %r14
    jge .done_g_k
    
    /* E[i*nj + k] */
    mov %r12, %rax
    imul -64(%rbp), %rax
    add %r14, %rax
    movsd (%r10, %rax, 8), %xmm1
    
    /* F[k*nl + j] */
    mov %r14, %rax
    imul -80(%rbp), %rax
    add %r13, %rax
    movsd (%r11, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp .loop_g_k
    
.done_g_k:
    /* Store G[i*nl + j] */
    mov %r12, %rax
    imul -80(%rbp), %rax
    add %r13, %rax
    movsd %xmm0, (%r15, %rax, 8)
    
    inc %r13
    jmp .loop_g_j
    
.next_g_i:
    inc %r12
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
