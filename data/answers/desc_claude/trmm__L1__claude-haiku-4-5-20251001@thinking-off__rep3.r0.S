.globl trmm
.align 16
trmm:
    # Arguments:
    # rdi = m (long)
    # rsi = n (long)
    # xmm0 = alpha (double)
    # rdx = A pointer
    # rcx = B pointer
    
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Store alpha in xmm15 for later use
    movsd %xmm0, %xmm15
    
    # Check if m < 1 or n < 1
    test %rdi, %rdi
    jle .exit
    test %rsi, %rsi
    jle .exit
    
    # r12 = m
    # r13 = n
    # r14 = A pointer
    # r15 = B pointer
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    # Process each row i from 0 to m-1
    xor %rbx, %rbx           # i = 0
    
.row_loop:
    cmp %rbx, %r12           # if i >= m, exit
    jle .exit
    
    # For row i, process each column j from 0 to n-1
    xor %r8, %r8             # j = 0
    
.col_loop:
    cmp %r8, %r13            # if j >= n, next row
    jle .next_row
    
    # Compute B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    
    # Load B[i][j]
    mov %rbx, %rax
    imul %r13, %rax          # i * n
    add %r8, %rax            # i * n + j
    movsd (%r15, %rax, 8), %xmm1  # Load B[i][j]
    
    # Compute the sum: sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    xorpd %xmm2, %xmm2      # sum = 0
    
    # k loop from i+1 to m-1
    lea 1(%rbx), %r9         # k = i + 1
    
.sum_loop:
    cmp %r9, %r12            # if k >= m, exit sum loop
    jle .sum_done
    
    # Load A[k][i]
    mov %r9, %rax
    imul %r12, %rax          # k * m
    add %rbx, %rax           # k * m + i
    movsd (%r14, %rax, 8), %xmm3  # Load A[k][i]
    
    # Load B[k][j]
    mov %r9, %rax
    imul %r13, %rax          # k * n
    add %r8, %rax            # k * n + j
    movsd (%r15, %rax, 8), %xmm4  # Load B[k][j]
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3       # A[k][i] * B[k][j]
    addsd %xmm3, %xmm2       # sum += A[k][i] * B[k][j]
    
    inc %r9
    jmp .sum_loop
    
.sum_done:
    # Add B[i][j] to sum
    addsd %xmm1, %xmm2       # sum + B[i][j]
    
    # Multiply by alpha
    mulsd %xmm15, %xmm2      # alpha * (B[i][j] + sum)
    
    # Store result back to B[i][j]
    mov %rbx, %rax
    imul %r13, %rax          # i * n
    add %r8, %rax            # i * n + j
    movsd %xmm2, (%r15, %rax, 8)  # Store B[i][j]
    
    inc %r8
    jmp .col_loop
    
.next_row:
    inc %rbx
    jmp .row_loop
    
.exit:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
