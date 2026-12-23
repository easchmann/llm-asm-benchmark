.globl cholesky

cholesky:
    xor %rcx, %rcx          # j = 0
    
.loop_j:
    cmp %rdi, %rcx          # if j >= n
    jge .success
    
    # Compute d = A[j][j] - sum(A[j][k]^2 for k < j)
    mov %rcx, %rax
    imul %rdi, %rax         # rax = j * n
    add %rcx, %rax          # rax = j * n + j
    
    movsd (%rsi, %rax, 8), %xmm0  # xmm0 = A[j][j]
    
    # Sum of squares
    xorpd %xmm1, %xmm1
    xor %r8, %r8            # k = 0
    
.sum_squares:
    cmp %rcx, %r8
    jge .sum_done
    
    mov %rcx, %rax
    imul %rdi, %rax
    add %r8, %rax           # rax = j * n + k
    
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r8
    jmp .sum_squares
    
.sum_done:
    subsd %xmm1, %xmm0      # xmm0 = d
    
    # Check if d > 0
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe .not_positive
    
    # A[j][j] = sqrt(d)
    sqrtsd %xmm0, %xmm0
    mov %rcx, %rax
    imul %rdi, %rax
    add %rcx, %rax
    movsd %xmm0, (%rsi, %rax, 8)
    
    # Loop over rows
    lea 1(%rcx), %r9        # i = j + 1
    
.loop_i:
    cmp %rdi, %r9
    jge .next_j
    
    # Get A[i][j]
    mov %r9, %rax
    imul %rdi, %rax
    add %rcx, %rax
    movsd (%rsi, %rax, 8), %xmm3
    
    # Sum of products
    xorpd %xmm4, %xmm4
    xor %r8, %r8            # k = 0
    
.sum_products:
    cmp %rcx, %r8
    jge .products_done
    
    # Get A[i][k]
    mov %r9, %rax
    imul %rdi, %rax
    add %r8, %rax
    movsd (%rsi, %rax, 8), %xmm5
    
    # Get A[j][k]
    mov %rcx, %rax
    imul %rdi, %rax
    add %r8, %rax
    movsd (%rsi, %rax, 8), %xmm6
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r8
    jmp .sum_products
    
.products_done:
    subsd %xmm4, %xmm3
    
    # Get A[j][j]
    mov %rcx, %rax
    imul %rdi, %rax
    add %rcx, %rax
    movsd (%rsi, %rax, 8), %xmm7
    
    divsd %xmm7, %xmm3
    
    # Store result
    mov %r9, %rax
    imul %rdi, %rax
    add %rcx, %rax
    movsd %xmm3, (%rsi, %rax, 8)
    
    inc %r9
    jmp .loop_i
    
.next_j:
    inc %rcx
    jmp .loop_j
    
.not_positive:
    mov %rcx, %rax
    inc %rax                # return j + 1
    ret
    
.success:
    xor %rax, %rax          # return 0
    ret
