.globl mm2
mm2:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Store alpha and beta on stack
    movsd %xmm0, 8(%rsp)
    movsd %xmm1, (%rsp)
    
    # Load B, C, D pointers from stack
    mov 16(%rbp), %r10
    mov 24(%rbp), %r11
    mov 32(%rbp), %r12
    
    # Step 1: Compute tmp = alpha * A * B
    xor %r13, %r13
loop_i_tmp:
    cmp %rdi, %r13
    jge done_tmp
    
    xor %r14, %r14
loop_j_tmp:
    cmp %rsi, %r14
    jge next_i_tmp
    
    pxor %xmm2, %xmm2
    xor %r15, %r15
loop_k_tmp:
    cmp %rdx, %r15
    jge end_k_tmp
    
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp loop_k_tmp
    
end_k_tmp:
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm2
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp loop_j_tmp
    
next_i_tmp:
    inc %r13
    jmp loop_i_tmp
    
done_tmp:
    # Step 2: Compute D = beta * D + tmp * C
    xor %r13, %r13
loop_i_d:
    cmp %rdi, %r13
    jge done_d
    
    xor %r14, %r14
loop_l_d:
    cmp %rcx, %r14
    jge next_i_d
    
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm2
    movsd (%rsp), %xmm0
    mulsd %xmm0, %xmm2
    
    pxor %xmm3, %xmm3
    xor %r15, %r15
loop_j_d:
    cmp %rsi, %r15
    jge end_j_d
    
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8, %rax, 8), %xmm4
    
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11, %rax, 8), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r15
    jmp loop_j_d
    
end_j_d:
    addsd %xmm3, %xmm2
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r14
    jmp loop_l_d
    
next_i_d:
    inc %r13
    jmp loop_i_d
    
done_d:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
