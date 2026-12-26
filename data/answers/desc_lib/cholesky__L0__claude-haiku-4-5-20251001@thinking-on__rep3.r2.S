.globl cholesky
cholesky:
    # rdi = n, rsi = &A[0]
    # Return: rax = 0 on success, j+1 if not positive definite
    
    xorq %r8, %r8           # j = 0
    
.L_j_loop:
    cmpq %rdi, %r8          # j < n?
    jge .L_return_success
    
    # Load d = A[j*n + j]
    movq %r8, %rax
    imulq %rdi, %rax        # rax = j*n
    addq %r8, %rax          # rax = j*n + j
    movsd (%rsi,%rax,8), %xmm0
    
    # First k-loop: compute d -= sum of (A[j*n + k])^2
    xorq %r9, %r9           # k = 0
    
.L_k1_loop:
    cmpq %r8, %r9           # k < j?
    jge .L_k1_done
    
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    mulsd %xmm1, %xmm1      # square it
    subsd %xmm1, %xmm0      # d -= xmm1
    
    incq %r9
    jmp .L_k1_loop
    
.L_k1_done:
    # Check if d > 0.0
    pxor %xmm1, %xmm1       # xmm1 = 0.0
    comisd %xmm1, %xmm0     # compare d with 0
    jbe .L_return_error     # if d <= 0, return error
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # Store A[j*n + j] = d
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd %xmm0, (%rsi,%rax,8)
    
    # Loop over i = j+1 to n-1
    movq %r8, %r10
    incq %r10
    
.L_i_loop:
    cmpq %rdi, %r10         # i < n?
    jge .L_i_done
    
    # Load s = A[i*n + j]
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd (%rsi,%rax,8), %xmm2
    
    # Second k-loop: s -= sum of A[i*n + k] * A[j*n + k]
    xorq %r11, %r11         # k = 0
    
.L_k2_loop:
    cmpq %r8, %r11          # k < j?
    jge .L_k2_done
    
    # Load A[i*n + k]
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm3
    
    # Load A[j*n + k]
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm4
    
    # s -= A[i*n + k] * A[j*n + k]
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    incq %r11
    jmp .L_k2_loop
    
.L_k2_done:
    # A[i*n + j] = s / d
    divsd %xmm0, %xmm2
    
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd %xmm2, (%rsi,%rax,8)
    
    incq %r10
    jmp .L_i_loop
    
.L_i_done:
    incq %r8
    jmp .L_j_loop
    
.L_return_success:
    xorq %rax, %rax
    ret
    
.L_return_error:
    movq %r8, %rax
    incq %rax
    ret
