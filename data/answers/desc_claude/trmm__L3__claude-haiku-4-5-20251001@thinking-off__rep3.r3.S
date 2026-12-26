.globl trmm
.text
trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    movsd %xmm0, -8(%rbp)  # save alpha
    
    xor %r8, %r8        # i = 0
    
.row_loop:
    cmp %r8, %r12
    jge .done_rows
    
    # For row i of B, compute B[i,j] = alpha * sum(A[k,i] * B[k,j] for k >= i)
    xor %rcx, %rcx      # j = 0
    
.j_loop:
    cmp %rcx, %r13
    jge .j_done
    
    # Accumulate sum for B[i,j]
    pxor %xmm2, %xmm2   # xmm2 = sum = 0
    mov %r8, %r10       # k = i
    
.k_loop:
    cmp %r10, %r12
    jge .k_done
    
    # Get A[k,i]: index k*m + i
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r14, %rax, 8), %xmm3   # xmm3 = A[k,i]
    
    # Get B[k,j]: index k*n + j
    mov %r10, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r15, %rax, 8), %xmm4   # xmm4 = B[k,j]
    
    mulsd %xmm3, %xmm4             # xmm4 *= A[k,i]
    addsd %xmm4, %xmm2             # xmm2 += xmm4
    
    inc %r10
    jmp .k_loop
    
.k_done:
    # B[i,j] = alpha * sum
    movsd -8(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    # Store B[i,j]
    mov %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %rcx
    jmp .j_loop
    
.j_done:
    inc %r8
    jmp .row_loop
    
.done_rows:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
