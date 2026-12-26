.globl cholesky
.text
cholesky:
    # rdi = n, rsi = A
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    cmp $0, %rdi
    jle error_return
    
    xor %r12, %r12  # k = 0
    
loop_k:
    cmp %r12, %rdi
    jle done
    
    # Compute A[k,k] = sqrt(A[k,k] - sum of A[k,j]^2 for j < k)
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    # Sum A[k,j]^2 for j < k
    xorpd %xmm1, %xmm1
    xor %r13, %r13
    
loop_sum_k:
    cmp %r13, %r12
    jge end_sum_k
    
    mov %r12, %r14
    imul %rdi, %r14
    add %r13, %r14
    
    movsd (%rsi, %r14, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r13
    jmp loop_sum_k
    
end_sum_k:
    subsd %xmm1, %xmm0
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe not_positive_definite
    
    sqrtsd %xmm0, %xmm0
    
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm0, (%rsi, %rax, 8)
    
    # Process rows i > k
    mov %r12, %r13
    inc %r13
    
loop_i:
    cmp %r13, %rdi
    jge end_loop_i
    
    xorpd %xmm1, %xmm1
    xor %r14, %r14
    
loop_sum_ij:
    cmp %r14, %r12
    jge end_sum_ij
    
    mov %r13, %r15
    imul %rdi, %r15
    add %r14, %r15
    
    movsd (%rsi, %r15, 8), %xmm2
    
    mov %r12, %rax
    imul %rdi, %rax
    add %r14, %rax
    
    movsd (%rsi, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r14
    jmp loop_sum_ij
    
end_sum_ij:
    mov %r13, %r14
    imul %rdi, %r14
    add %r12, %r14
    
    movsd (%rsi, %r14, 8), %xmm2
    subsd %xmm1, %xmm2
    
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    
    movsd (%rsi, %rax, 8), %xmm0
    divsd %xmm0, %xmm2
    
    mov %r13, %r14
    imul %rdi, %r14
    add %r12, %r14
    movsd %xmm2, (%rsi, %r14, 8)
    
    inc %r13
    jmp loop_i
    
end_loop_i:
    inc %r12
    jmp loop_k
    
done:
    xor %eax, %eax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
    
error_return:
    mov $1, %eax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
    
not_positive_definite:
    mov %r12, %rax
    inc %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
