.globl trmm
trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    movsd %xmm0, %xmm4     # Save alpha in xmm4
    
    mov %rdi, %rbx         # m
    mov %rsi, %r12         # n
    mov %rdx, %r13         # A
    mov %rcx, %r14         # B
    
    xor %r8, %r8           # i = 0
    
.Li:
    cmp %r8, %rbx
    jge .Lend_i
    
    xor %r9, %r9           # j = 0
    
.Lj:
    cmp %r9, %r12
    jge .Lend_j
    
    # Load B[i*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm1
    
    mov %r8, %r10
    inc %r10               # k = i + 1
    
.Lk:
    cmp %r10, %rbx
    jle .Lend_k
    
    # Load A[k*m + i]
    mov %r10, %rax
    imul %rbx, %rax
    add %r8, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    # Load B[k*n + j]
    mov %r10, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm3
    
    # B[i*n+j] += A[k*m+i] * B[k*n+j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .Lk
    
.Lend_k:
    # B[i*n+j] = alpha * B[i*n+j]
    mulsd %xmm4, %xmm1
    
    # Store B[i*n+j]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %r9
    jmp .Lj
    
.Lend_j:
    inc %r8
    jmp .Li
    
.Lend_i:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
