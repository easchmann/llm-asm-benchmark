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
    
    # Accumulate B[i,:] += sum(A[k,i] * B[k,:] for k > i)
    mov %r8, %r10       # k = i + 1
    inc %r10
    
.k_loop:
    cmp %r10, %r12
    jge .k_done
    
    # A[k,i] at index k*m + i
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r14, %rax, 8), %xmm1   # xmm1 = A[k,i]
    
    xor %rcx, %rcx      # j = 0
    
.j_loop:
    cmp %rcx, %r13
    jge .j_done
    
    # B[i,j] at index i*n + j
    mov %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    
    # B[k,j] at index k*n + j
    mov %r10, %rbx
    imul %r13, %rbx
    add %rcx, %rbx
    
    movsd (%r15, %rax, 8), %xmm2   # xmm2 = B[i,j]
    movsd (%r15, %rbx, 8), %xmm3   # xmm3 = B[k,j]
    
    mulsd %xmm1, %xmm3             # xmm3 *= A[k,i]
    addsd %xmm3, %xmm2             # xmm2 += xmm3
    
    movsd %xmm2, (%r15, %rax, 8)   # B[i,j] = xmm2
    
    inc %rcx
    jmp .j_loop
    
.j_done:
    inc %r10
    jmp .k_loop
    
.k_done:
    # Scale B[i,:] by alpha
    movsd -8(%rbp), %xmm0
    xor %rcx, %rcx
    
.scale_loop:
    cmp %rcx, %r13
    jge .scale_done
    
    mov %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    
    movsd (%r15, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %rcx
    jmp .scale_loop
    
.scale_done:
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
