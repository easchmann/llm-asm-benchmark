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
    sub $16, %rsp
    
    mov %rdi, %r12           /* r12 = m */
    mov %rsi, %r13           /* r13 = n */
    movsd %xmm0, -16(%rbp)   /* save alpha on stack */
    mov %rdx, %r14           /* r14 = A */
    mov %rcx, %r15           /* r15 = B */
    
    test %r12, %r12
    jle .done
    test %r13, %r13
    jle .done
    
    xor %r8, %r8             /* r8 = i */
    
.loop_i:
    cmp %r8, %r12
    jge .done
    
    mov %r8, %r9
    imul %r13, %r9           /* r9 = i * n */
    
    movsd -16(%rbp), %xmm0   /* xmm0 = alpha */
    xor %r10, %r10           /* r10 = j */
    
.loop_j_scale:
    cmp %r10, %r13
    jge .loop_j_scale_end
    
    mov %r9, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r10
    jmp .loop_j_scale
    
.loop_j_scale_end:
    
    mov %r8, %r11
    inc %r11
    
.loop_k:
    cmp %r11, %r12
    jge .next_i
    
    mov %r11, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r14, %rax, 8), %xmm1
    
    mov %r11, %rax
    imul %r13, %rax
    
    xor %r10, %r10
    
.loop_j_add:
    cmp %r10, %r13
    jge .loop_k_next
    
    mov %r9, %rbx
    add %r10, %rbx
    
    mov %rax, %rcx
    add %r10, %rcx
    
    movsd (%r15, %rbx, 8), %xmm2
    movsd (%r15, %rcx, 8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r15, %rbx, 8)
    
    inc %r10
    jmp .loop_j_add
    
.loop_k_next:
    inc %r11
    jmp .loop_k
    
.next_i:
    inc %r8
    jmp .loop_i
    
.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
