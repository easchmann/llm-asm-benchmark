.globl trmm

trmm:
    # Arguments (System V x86-64 calling convention):
    # rdi = m
    # rsi = n
    # xmm0 = alpha (double)
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    # We'll implement the algorithm:
    # for (long i = 0; i < m; i++)
    #     for (long j = 0; j < n; j++) {
    #         for (long k = i + 1; k < m; k++)
    #             B[i * n + j] += A[k * m + i] * B[k * n + j];
    #         B[i * n + j] = alpha * B[i * n + j];
    #     }
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save alpha in xmm15 (callee-saved in some contexts, but we'll preserve it)
    movaps %xmm0, %xmm15
    
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = B
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    # Outer loop: for i = 0 to m-1
    xor %rbx, %rbx           # i = 0
    
.loop_i:
    cmp %r12, %rbx
    jge .done
    
    # Middle loop: for j = 0 to n-1
    xor %r8, %r8            # j = 0
    
.loop_j:
    cmp %r13, %r8
    jge .next_i
    
    # Calculate B[i*n + j] offset
    mov %rbx, %rax
    imul %r13, %rax         # rax = i * n
    add %r8, %rax           # rax = i * n + j
    
    # Load B[i*n + j]
    movsd (%r15, %rax, 8), %xmm1
    
    # Inner loop: for k = i+1 to m-1
    mov %rbx, %r9           # k = i
    add $1, %r9             # k = i + 1
    
.loop_k:
    cmp %r12, %r9
    jge .end_k
    
    # Calculate A[k*m + i]
    mov %r9, %r10
    imul %r12, %r10         # r10 = k * m
    add %rbx, %r10          # r10 = k * m + i
    
    # Load A[k*m + i]
    movsd (%r14, %r10, 8), %xmm2
    
    # Calculate B[k*n + j]
    mov %r9, %r10
    imul %r13, %r10         # r10 = k * n
    add %r8, %r10           # r10 = k * n + j
    
    # Load B[k*n + j]
    movsd (%r15, %r10, 8), %xmm3
    
    # B[i*n + j] += A[k*m + i] * B[k*n + j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r9
    jmp .loop_k
    
.end_k:
    # B[i*n + j] = alpha * B[i*n + j]
    mulsd %xmm15, %xmm1
    
    # Store result back
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r8
    jmp .loop_j
    
.next_i:
    inc %rbx
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
