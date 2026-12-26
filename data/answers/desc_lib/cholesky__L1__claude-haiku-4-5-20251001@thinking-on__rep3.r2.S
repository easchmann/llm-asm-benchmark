.text
.globl cholesky

cholesky:
    push %r12          # Save r12 (callee-saved register)
    
    # rdi = n
    # rsi = A
    
    testq %rdi, %rdi
    jle .return_0
    
    xorq %r8, %r8          # j = 0
    
.column_loop:
    cmpq %rdi, %r8
    jge .return_0
    
    # Calculate sum of A[j][k]^2 for k = 0 to j-1
    xorpd %xmm1, %xmm1    # xmm1 = sum
    
    testq %r8, %r8
    jz .diag_sum_done
    
    xorq %r10, %r10        # k = 0
    
.diag_sum_loop:
    cmpq %r8, %r10
    jge .diag_sum_done
    
    # A[j][k] at index j*n + k
    movq %r8, %r11
    imulq %rdi, %r11
    addq %r10, %r11
    
    movsd (%rsi,%r11,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r10
    jmp .diag_sum_loop
    
.diag_sum_done:
    # A[j][j] at index j*n + j
    movq %r8, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    
    # d = A[j][j] - sum
    movsd (%rsi,%r11,8), %xmm0
    subsd %xmm1, %xmm0
    
    # Check if d > 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .return_j_plus_1
    
    # A[j][j] = sqrt(d)
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rsi,%r11,8)
    
    # Process rows i from j+1 to n-1
    leaq 1(%r8), %r9
    cmpq %rdi, %r9
    jge .next_column
    
.row_loop:
    # A[i][j] at index i*n + j
    movq %r9, %r12
    imulq %rdi, %r12
    addq %r8, %r12
    
    # Calculate sum of A[i][k]*A[j][k] for k = 0 to j-1
    xorpd %xmm1, %xmm1
    
    testq %r8, %r8
    jz .prod_sum_done
    
    xorq %r10, %r10        # k = 0
    
.prod_sum_loop:
    cmpq %r8, %r10
    jge .prod_sum_done
    
    # A[i][k] at index i*n + k
    movq %r9, %r11
    imulq %rdi, %r11
    addq %r10, %r11
    movsd (%rsi,%r11,8), %xmm2
    
    # A[j][k] at index j*n + k
    movq %r8, %r11
    imulq %rdi, %r11
    addq %r10, %r11
    movsd (%rsi,%r11,8), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r10
    jmp .prod_sum_loop
    
.prod_sum_done:
    # A[i][j] = (A[i][j] - sum) / A[j][j]
    movsd (%rsi,%r12,8), %xmm0
    subsd %xmm1, %xmm0
    
    # Get A[j][j]
    movq %r8, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    
    movsd (%rsi,%r11,8), %xmm2
    divsd %xmm2, %xmm0
    
    movsd %xmm0, (%rsi,%r12,8)
    
    incq %r9
    cmpq %rdi, %r9
    jl .row_loop
    
.next_column:
    incq %r8
    jmp .column_loop
    
.return_j_plus_1:
    leaq 1(%r8), %rax
    pop %r12           # Restore r12
    ret
    
.return_0:
    xorq %rax, %rax
    pop %r12           # Restore r12
    ret
