.globl mm2
.type mm2, @function
mm2:
    /* Arguments (System V AMD64 ABI):
       rdi = ni, rsi = nj, rdx = nk, rcx = nl
       r8 = tmp, r9 = A
       Stack: 8(rsp) = B, 16(rsp) = C, 24(rsp) = D
       xmm0 = alpha, xmm1 = beta
    */
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp               /* Allocate space for saved registers */
    
    /* Save arguments to preserved registers */
    mov %rdi, %r12              /* r12 = ni */
    mov %rsi, %r13              /* r13 = nj */
    mov %rdx, %r14              /* r14 = nk */
    mov %rcx, %r15              /* r15 = nl */
    
    /* Save xmm values and pointers */
    movsd %xmm0, 0(%rsp)        /* stack[0] = alpha */
    movsd %xmm1, 8(%rsp)        /* stack[8] = beta */
    
    mov %r8, 16(%rsp)           /* stack[16] = tmp */
    mov %r9, 24(%rsp)           /* stack[24] = A */
    
    /* Load pointers from incoming stack (adjusted for 40 bytes pushed) */
    mov 72(%rsp), %rbx          /* rbx = B (40 + 32 = 72) */
    mov 80(%rsp), %r10          /* r10 = C */
    mov 88(%rsp), %r11          /* r11 = D */
    
    /* Phase 1: tmp = alpha * A * B (ni x nj matrix) */
    xor %rax, %rax              /* i = 0 */
.loop_i_ab:
    cmp %r12, %rax
    jge .end_loop_i_ab
    
    xor %rcx, %rcx              /* j = 0 */
.loop_j_ab:
    cmp %r13, %rcx
    jge .end_loop_j_ab
    
    xorpd %xmm2, %xmm2          /* accumulator = 0 */
    
    xor %rdx, %rdx              /* k = 0 */
.loop_k_ab:
    cmp %r14, %rdx
    jge .end_loop_k_ab
    
    /* A[i*nk + k] */
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    mov 24(%rsp), %r9           /* reload A pointer */
    movsd (%r9,%rsi,8), %xmm3
    
    /* B[k*nj + j] */
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd (%rbx,%rsi,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .loop_k_ab
    
.end_loop_k_ab:
    /* tmp[i*nj + j] = alpha * accumulator */
    movsd 0(%rsp), %xmm0
    mulsd %xmm0, %xmm2
    
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    mov 16(%rsp), %r8           /* reload tmp pointer */
    movsd %xmm2, (%r8,%rsi,8)
    
    inc %rcx
    jmp .loop_j_ab
    
.end_loop_j_ab:
    inc %rax
    jmp .loop_i_ab
    
.end_loop_i_ab:
    
    /* Phase 2: D = tmp * C + beta * D (ni x nl matrix) */
    xor %rax, %rax              /* i = 0 */
.loop_i_cd:
    cmp %r12, %rax
    jge .end_loop_i_cd
    
    xor %rcx, %rcx              /* l = 0 */
.loop_l_cd:
    cmp %r15, %rcx
    jge .end_loop_l_cd
    
    xorpd %xmm2, %xmm2          /* accumulator = 0 */
    
    xor %rdx, %rdx              /* j = 0 */
.loop_j_cd:
    cmp %r13, %rdx
    jge .end_loop_j_cd
    
    /* tmp[i*nj + j] */
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    mov 16(%rsp), %r8           /* reload tmp pointer */
    movsd (%r8,%rsi,8), %xmm3
    
    /* C[j*nl + l] */
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r10,%rsi,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .loop_j_cd
    
.end_loop_j_cd:
    /* D[i*nl + l] = tmp*C + beta * D[i*nl + l] */
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    
    movsd (%r11,%rsi,8), %xmm3
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm3
    addsd %xmm2, %xmm3
    
    movsd %xmm3, (%r11,%rsi,8)
    
    inc %rcx
    jmp .loop_l_cd
    
.end_loop_l_cd:
    inc %rax
    jmp .loop_i_cd
    
.end_loop_i_cd:
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
