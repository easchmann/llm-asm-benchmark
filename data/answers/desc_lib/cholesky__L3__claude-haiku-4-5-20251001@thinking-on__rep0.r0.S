.text
.globl cholesky

cholesky:
    # rdi = n
    # rsi = *A
    # Return: rax = 0 on success, k+1 on failure
    
    # Check if n < 1 (defensive check)
    cmpq $1, %rdi
    jl .return_zero
    
    xorq %r8, %r8         # k = 0
    
.k_loop:
    cmpq %rdi, %r8        # if k >= n, we're done
    jge .return_zero
    
    # Calculate L[k,k] = sqrt(A[k,k] - sum(L[k,j]^2 for j = 0 to k-1))
    # Index of A[k,k] is k*n + k
    movq %r8, %r9
    imulq %rdi, %r9       # r9 = k*n
    addq %r8, %r9         # r9 = k*n + k
    movsd (%rsi, %r9, 8), %xmm0  # xmm0 = A[k,k]
    
    # Calculate sum of L[k,j]^2 for j = 0 to k-1
    xorpd %xmm4, %xmm4   # xmm4 = 0.0 (sum)
    xorq %r10, %r10       # j = 0
    
.sum1_loop:
    cmpq %r8, %r10        # if j >= k, done with sum
    jge .sum1_done
    
    # Index of L[k,j] is k*n + j
    movq %r8, %r11
    imulq %rdi, %r11      # r11 = k*n
    addq %r10, %r11       # r11 = k*n + j
    movsd (%rsi, %r11, 8), %xmm1  # xmm1 = L[k,j]
    mulsd %xmm1, %xmm1   # xmm1 = L[k,j]^2
    addsd %xmm1, %xmm4   # sum += L[k,j]^2
    
    incq %r10
    jmp .sum1_loop
    
.sum1_done:
    subsd %xmm4, %xmm0   # xmm0 = A[k,k] - sum
    
    # Check if xmm0 <= 0 (not positive definite)
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0  # compare xmm0 vs 0.0
    jbe .not_positive_definite  # if xmm0 <= 0, return error
    
    # L[k,k] = sqrt(xmm0)
    sqrtsd %xmm0, %xmm3  # xmm3 = sqrt(A[k,k] - sum)
    
    # Store L[k,k] back to A[k,k]
    movsd %xmm3, (%rsi, %r9, 8)
    
    # Now calculate L[i,k] for i = k+1 to n-1
    movq %r8, %r9
    addq $1, %r9          # r9 = i = k+1
    
.i_loop:
    cmpq %rdi, %r9        # if i >= n, done with this k
    jge .next_k
    
    # Calculate L[i,k] = (A[i,k] - sum(L[i,j]*L[k,j] for j = 0 to k-1)) / L[k,k]
    # Index of A[i,k] is i*n + k
    movq %r9, %r11
    imulq %rdi, %r11      # r11 = i*n
    addq %r8, %r11        # r11 = i*n + k
    movsd (%rsi, %r11, 8), %xmm0  # xmm0 = A[i,k]
    
    # Calculate sum of L[i,j]*L[k,j] for j = 0 to k-1
    xorpd %xmm4, %xmm4   # xmm4 = 0.0 (sum)
    xorq %r10, %r10       # j = 0
    
.sum2_loop:
    cmpq %r8, %r10        # if j >= k, done with sum
    jge .sum2_done
    
    # Index of L[i,j] is i*n + j
    movq %r9, %r11
    imulq %rdi, %r11      # r11 = i*n
    addq %r10, %r11       # r11 = i*n + j
    movsd (%rsi, %r11, 8), %xmm1  # xmm1 = L[i,j]
    
    # Index of L[k,j] is k*n + j
    movq %r8, %rcx
    imulq %rdi, %rcx      # rcx = k*n
    addq %r10, %rcx       # rcx = k*n + j
    movsd (%rsi, %rcx, 8), %xmm2  # xmm2 = L[k,j]
    
    mulsd %xmm2, %xmm1   # xmm1 = L[i,j] * L[k,j]
    addsd %xmm1, %xmm4   # sum += L[i,j]*L[k,j]
    
    incq %r10
    jmp .sum2_loop
    
.sum2_done:
    # xmm0 = A[i,k] - sum
    subsd %xmm4, %xmm0
    
    # xmm0 = xmm0 / L[k,k]
    divsd %xmm3, %xmm0
    
    # Store L[i,k] back to A[i,k]
    movq %r9, %r11
    imulq %rdi, %r11      # r11 = i*n
    addq %r8, %r11        # r11 = i*n + k
    movsd %xmm0, (%rsi, %r11, 8)
    
    incq %r9
    jmp .i_loop
    
.next_k:
    incq %r8
    jmp .k_loop
    
.return_zero:
    xorl %eax, %eax
    ret
    
.not_positive_definite:
    # Return k + 1
    movq %r8, %rax
    addq $1, %rax
    ret
