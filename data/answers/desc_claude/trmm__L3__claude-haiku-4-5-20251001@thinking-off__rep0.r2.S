.globl trmm
.type trmm, @function
trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    mov %rdi, %r12           /* r12 = m */
    mov %rsi, %r13           /* r13 = n */
    movsd %xmm0, -40(%rsp)   /* save alpha on stack */
    mov %rdx, %r14           /* r14 = A */
    mov %rcx, %r15           /* r15 = B */
    
    test %r12, %r12
    jle .done
    test %r13, %r13
    jle .done
    
    xor %r8, %r8             /* r8 = i (row of B) */
    
.loop_i:
    cmp %r8, %r12
    jge .done
    
    xor %r10, %r10           /* r10 = j (column of B) */
    
.loop_j:
    cmp %r10, %r13
    jge .next_i
    
    /* Compute B[i,j] = alpha * sum_{k=0}^{i} A[k,i] * B[k,j] */
    xorpd %xmm2, %xmm2      /* xmm2 = accumulator */
    xor %r11, %r11          /* r11 = k */
    
.loop_k:
    cmp %r11, %r8
    jg .loop_k_end
    
    /* Load A[k,i] = A[k*m + i] */
    mov %r11, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r14, %rax, 8), %xmm0
    
    /* Load B[k,j] = B[k*n + j] */
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm1
    
    /* Accumulate: xmm2 += A[k,i] * B[k,j] */
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    
    inc %r11
    jmp .loop_k
    
.loop_k_end:
    /* Handle k = i: A[i,i] = 1 (unit diagonal) */
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm0
    addsd %xmm0, %xmm2
    
    /* Multiply by alpha and store */
    movsd -40(%rsp), %xmm0
    mulsd %xmm0, %xmm2
    
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %r10
    jmp .loop_j
    
.next_i:
    inc %r8
    jmp .loop_i
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
