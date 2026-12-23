.globl trmm
trmm:
    # Arguments (System V x86-64 calling convention):
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    
    # Preserve callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12         # r12 = m
    mov %rsi, %r13         # r13 = n
    mov %rdx, %r14         # r14 = A (pointer)
    mov %rcx, %r15         # r15 = B (pointer)
    # xmm0 already contains alpha
    
    # Outer loop: for i = 0 to m-1
    xor %r9, %r9           # r9 = i = 0
loop_i:
    cmp %r12, %r9
    jge end_i
    
    # Calculate &B[i*n]
    mov %r9, %rax
    imul %r13, %rax        # rax = i * n
    lea (%r15, %rax, 8), %rbx  # rbx = &B[i*n]
    
    # Middle loop: for j = 0 to n-1
    xor %r10, %r10         # r10 = j = 0
loop_j:
    cmp %r13, %r10
    jge end_j
    
    # Load B[i*n + j] into xmm1
    movsd (%rbx, %r10, 8), %xmm1
    
    # Inner loop: for k = i+1 to m-1
    lea 1(%r9), %r11       # r11 = i + 1
loop_k:
    cmp %r12, %r11
    jge end_k
    
    # Load A[k*m + i]
    mov %r11, %rax
    imul %r12, %rax        # rax = k * m
    add %r9, %rax          # rax = k * m + i
    movsd (%r14, %rax, 8), %xmm2
    
    # Load B[k*n + j]
    mov %r11, %rax
    imul %r13, %rax        # rax = k * n
    add %r10, %rax         # rax = k * n + j
    movsd (%r15, %rax, 8), %xmm3
    
    # Accumulate: xmm1 += A[k*m+i] * B[k*n+j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp loop_k
    
end_k:
    # Multiply accumulated value by alpha
    mulsd %xmm0, %xmm1
    
    # Store result back to B[i*n + j]
    movsd %xmm1, (%rbx, %r10, 8)
    
    inc %r10
    jmp loop_j
    
end_j:
    inc %r9
    jmp loop_i
    
end_i:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
