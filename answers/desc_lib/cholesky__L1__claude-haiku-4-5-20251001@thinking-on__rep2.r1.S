.globl cholesky
cholesky:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12      # n
    mov %rsi, %r13      # A
    
    xor %rbx, %rbx      # j = 0
    
.loop_j:
    cmp %r12, %rbx      # j >= n?
    jge .return_zero
    
    # Compute address of start of row j: A + j*n*8
    mov %rbx, %rax
    imul %r12, %rax     # rax = j*n
    lea (%r13, %rax, 8), %rax  # rax = A + j*n*8
    
    # d = A[j][j]
    movsd (%rax, %rbx, 8), %xmm0
    
    # Compute sum of A[j][k]^2 for k = 0 to j-1
    xorpd %xmm1, %xmm1
    xor %r14, %r14      # k = 0
    
.loop_k_col:
    cmp %rbx, %r14      # k >= j?
    jge .sum_done
    
    movsd (%rax, %r14, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r14
    jmp .loop_k_col
    
.sum_done:
    subsd %xmm1, %xmm0  # d = A[j][j] - sum
    
    # Check if d > 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .not_positive
    
    # A[j][j] = sqrt(d)
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rax, %rbx, 8)
    
    # For each row i from j+1 to n-1
    lea 1(%rbx), %r14   # i = j + 1
    
.loop_i:
    cmp %r12, %r14      # i >= n?
    jge .next_j
    
    # Compute address of start of row i: A + i*n*8
    mov %r14, %rcx
    imul %r12, %rcx
    lea (%r13, %rcx, 8), %rcx
    
    # Compute sum of A[i][k] * A[j][k] for k = 0 to j-1
    xorpd %xmm1, %xmm1
    xor %r8, %r8        # k = 0
    
.loop_k_row:
    cmp %rbx, %r8       # k >= j?
    jge .row_sum_done
    
    movsd (%rcx, %r8, 8), %xmm2
    movsd (%rax, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r8
    jmp .loop_k_row
    
.row_sum_done:
    # A[i][j] = (A[i][j] - sum) / A[j][j]
    movsd (%rcx, %rbx, 8), %xmm2
    subsd %xmm1, %xmm2
    movsd (%rax, %rbx, 8), %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, (%rcx, %rbx, 8)
    
    inc %r14
    jmp .loop_i
    
.next_j:
    inc %rbx
    jmp .loop_j
    
.not_positive:
    lea 1(%rbx), %rax   # return j+1
    jmp .done
    
.return_zero:
    xor %eax, %eax      # return 0
    
.done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
