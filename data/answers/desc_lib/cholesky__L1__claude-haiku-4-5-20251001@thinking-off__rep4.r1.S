.globl cholesky

.align 16
cholesky:
    # rdi = n
    # rsi = A (pointer to matrix)
    
    # Check if n < 1
    cmp $1, %rdi
    jl .return_zero
    
    # rax will hold j (current column)
    xor %rax, %rax
    
.column_loop:
    # Check if j < n
    cmp %rdi, %rax
    jge .return_zero
    
    # Compute d = A[j][j] - sum over k from 0 to j-1 of A[j][k]^2
    # offset for A[j][j] = (j*n + j)*8
    mov %rax, %rcx
    mov %rdi, %rdx
    imul %rcx, %rdx      # rdx = j*n
    add %rax, %rdx       # rdx = j*n + j
    imul $8, %rdx        # rdx = (j*n + j)*8
    
    movsd (%rsi, %rdx), %xmm0  # Load A[j][j]
    
    # Sum A[j][k]^2 for k = 0 to j-1
    xorpd %xmm1, %xmm1  # sum = 0
    xor %rcx, %rcx      # k = 0
    
.sum_loop_jk:
    cmp %rax, %rcx
    jge .sum_done_jk
    
    # Calculate offset for A[j][k] = (j*n + k)*8
    mov %rax, %rdx
    imul %rdi, %rdx      # rdx = j*n
    add %rcx, %rdx       # rdx = j*n + k
    imul $8, %rdx        # rdx = (j*n + k)*8
    
    movsd (%rsi, %rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rcx
    jmp .sum_loop_jk
    
.sum_done_jk:
    subsd %xmm1, %xmm0  # d = A[j][j] - sum
    
    # Check if d > 0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .not_positive
    
    # A[j][j] = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # Calculate offset for A[j][j]
    mov %rax, %rcx
    mov %rdi, %rdx
    imul %rcx, %rdx      # rdx = j*n
    add %rax, %rdx       # rdx = j*n + j
    imul $8, %rdx        # rdx = (j*n + j)*8
    
    movsd %xmm0, (%rsi, %rdx)  # Store sqrt(d)
    
    # For each row i from j+1 to n-1
    mov %rax, %r8       # i = j + 1
    add $1, %r8
    
.row_loop:
    cmp %rdi, %r8
    jge .next_column
    
    # Calculate offset for A[i][j] = (i*n + j)*8
    mov %r8, %rcx
    imul %rdi, %rcx      # rcx = i*n
    add %rax, %rcx       # rcx = i*n + j
    imul $8, %rcx        # rcx = (i*n + j)*8
    
    movsd (%rsi, %rcx), %xmm0  # Load A[i][j]
    
    # Compute sum over k from 0 to j-1 of A[i][k] * A[j][k]
    xorpd %xmm1, %xmm1  # sum = 0
    xor %r9, %r9        # k = 0
    
.sum_loop_ik:
    cmp %rax, %r9
    jge .sum_done_ik
    
    # Calculate offset for A[i][k] = (i*n + k)*8
    mov %r8, %rcx
    imul %rdi, %rcx      # rcx = i*n
    add %r9, %rcx        # rcx = i*n + k
    imul $8, %rcx        # rcx = (i*n + k)*8
    
    movsd (%rsi, %rcx), %xmm2
    
    # Calculate offset for A[j][k] = (j*n + k)*8
    mov %rax, %rcx
    imul %rdi, %rcx      # rcx = j*n
    add %r9, %rcx        # rcx = j*n + k
    imul $8, %rcx        # rcx = (j*n + k)*8
    
    movsd (%rsi, %rcx), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r9
    jmp .sum_loop_ik
    
.sum_done_ik:
    subsd %xmm1, %xmm0  # A[i][j] - sum
    
    # Load A[j][j] for division
    mov %rax, %rcx
    mov %rdi, %rdx
    imul %rcx, %rdx      # rdx = j*n
    add %rax, %rdx       # rdx = j*n + j
    imul $8, %rdx        # rdx = (j*n + j)*8
    
    movsd (%rsi, %rdx), %xmm2
    
    # Divide by A[j][j]
    divsd %xmm2, %xmm0
    
    # Store result in A[i][j]
    mov %r8, %rcx
    imul %rdi, %rcx      # rcx = i*n
    add %rax, %rcx       # rcx = i*n + j
    imul $8, %rcx        # rcx = (i*n + j)*8
    
    movsd %xmm0, (%rsi, %rcx)
    
    inc %r8
    jmp .row_loop
    
.next_column:
    inc %rax
    jmp .column_loop
    
.not_positive:
    # Return j + 1
    add $1, %rax
    ret
    
.return_zero:
    xor %rax, %rax
    ret
