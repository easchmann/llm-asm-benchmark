.globl cholesky
cholesky:
    # Arguments:
    # %rdi: n
    # %rsi: A (pointer to double array)
    
    testq %rdi, %rdi
    jle .done_0
    
    xorq %rcx, %rcx     # j = 0
    
.outer_loop:
    cmpq %rdi, %rcx     # j < n?
    jge .done_0
    
    # Load d = A[j*n + j]
    movq %rcx, %rax
    imulq %rdi, %rax
    addq %rcx, %rax     # rax = j*n + j
    movsd (%rsi, %rax, 8), %xmm0  # xmm0 = d
    
    # Subtract sum of squares: for k in 0..j-1: d -= A[j*n+k]^2
    xorq %r8, %r8       # k = 0
    
.subtract_loop:
    cmpq %rcx, %r8      # k < j?
    jge .subtract_done
    
    movq %rcx, %rax
    imulq %rdi, %rax
    addq %r8, %rax      # rax = j*n + k
    movsd (%rsi, %rax, 8), %xmm1  # xmm1 = A[j*n+k]
    mulsd %xmm1, %xmm1  # xmm1 = A[j*n+k]^2
    subsd %xmm1, %xmm0  # d -= A[j*n+k]^2
    
    incq %r8
    jmp .subtract_loop
    
.subtract_done:
    # Check if d > 0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0  # Compare d with 0.0
    jbe .not_positive
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # Store d back: A[j*n+j] = d
    movq %rcx, %rax
    imulq %rdi, %rax
    addq %rcx, %rax     # rax = j*n + j
    movsd %xmm0, (%rsi, %rax, 8)
    
    # Process rows: for i in j+1..n-1
    leaq 1(%rcx), %r9   # i = j + 1
    
.row_loop:
    cmpq %rdi, %r9      # i < n?
    jge .row_loop_done
    
    # Load s = A[i*n + j]
    movq %r9, %rax
    imulq %rdi, %rax
    addq %rcx, %rax     # rax = i*n + j
    movsd (%rsi, %rax, 8), %xmm1  # xmm1 = s
    
    # Subtract products: for k in 0..j-1: s -= A[i*n+k] * A[j*n+k]
    xorq %r8, %r8       # k = 0
    
.product_loop:
    cmpq %rcx, %r8      # k < j?
    jge .product_done
    
    movq %r9, %rax
    imulq %rdi, %rax
    addq %r8, %rax      # rax = i*n + k
    movsd (%rsi, %rax, 8), %xmm2  # xmm2 = A[i*n+k]
    
    movq %rcx, %rax
    imulq %rdi, %rax
    addq %r8, %rax      # rax = j*n + k
    movsd (%rsi, %rax, 8), %xmm3  # xmm3 = A[j*n+k]
    
    mulsd %xmm3, %xmm2  # xmm2 = A[i*n+k] * A[j*n+k]
    subsd %xmm2, %xmm1  # s -= xmm2
    
    incq %r8
    jmp .product_loop
    
.product_done:
    # Divide: s = s / d
    divsd %xmm0, %xmm1  # xmm1 = xmm1 / xmm0 (s / d)
    
    # Store: A[i*n+j] = s
    movq %r9, %rax
    imulq %rdi, %rax
    addq %rcx, %rax     # rax = i*n + j
    movsd %xmm1, (%rsi, %rax, 8)
    
    incq %r9
    jmp .row_loop
    
.row_loop_done:
    incq %rcx
    jmp .outer_loop
    
.not_positive:
    leaq 1(%rcx), %rax  # rax = j + 1
    ret
    
.done_0:
    xorq %rax, %rax     # rax = 0
    ret
