.globl trmm
.text
trmm:
    # Arguments (System V x86-64 calling convention):
    # rdi = m (long)
    # rsi = n (long)
    # xmm0 = alpha (double)
    # rdx = A (const double *)
    # rcx = B (double *)
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Move arguments to preserved registers
    mov %rdi, %r12       # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    movsd %xmm0, %xmm15 # xmm15 = alpha
    
    # Outer loop: for each row i of B
    xor %r8, %r8        # r8 = i
    
.Louter_i:
    cmp %r12, %r8       # compare i with m
    jge .Lend           # if i >= m, done
    
    # Inner loop: for each column j of B
    xor %r9, %r9        # r9 = j
    
.Linner_j:
    cmp %r13, %r9       # compare j with n
    jge .Lnext_i        # if j >= n, go to next i
    
    # Compute sum over k from i+1 to m-1 of A[k][i] * B[k][j]
    xorpd %xmm1, %xmm1  # xmm1 = sum = 0.0
    mov %r8, %r10       # r10 = k = i
    add $1, %r10        # r10 = k = i + 1
    
.Lsum_loop:
    cmp %r12, %r10      # compare k with m
    jge .Lsum_done      # if k >= m, done with sum
    
    # Load A[k][i]
    mov %r10, %rax
    imul %r12, %rax     # rax = k * m
    add %r8, %rax       # rax = k * m + i
    movsd (%r14,%rax,8), %xmm2  # xmm2 = A[k][i]
    
    # Load B[k][j]
    mov %r10, %rax
    imul %r13, %rax     # rax = k * n
    add %r9, %rax       # rax = k * n + j
    movsd (%r15,%rax,8), %xmm3  # xmm3 = B[k][j]
    
    # sum += A[k][i] * B[k][j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .Lsum_loop
    
.Lsum_done:
    # B[i][j] = alpha * (B[i][j] + sum)
    mov %r8, %rax
    imul %r13, %rax     # rax = i * n
    add %r9, %rax       # rax = i * n + j
    
    # Load B[i][j]
    movsd (%r15,%rax,8), %xmm2
    
    # B[i][j] + sum
    addsd %xmm1, %xmm2
    
    # alpha * (B[i][j] + sum)
    mulsd %xmm15, %xmm2
    
    # Store result back to B[i][j]
    movsd %xmm2, (%r15,%rax,8)
    
    inc %r9
    jmp .Linner_j
    
.Lnext_i:
    inc %r8
    jmp .Louter_i
    
.Lend:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
