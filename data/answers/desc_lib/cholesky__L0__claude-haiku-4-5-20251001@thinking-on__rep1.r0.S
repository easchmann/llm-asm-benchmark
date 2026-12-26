.globl cholesky

cholesky:
    # rdi = n
    # rsi = A
    # Return value: rax
    
    # Registers:
    # r8 = j
    # r9 = i
    # r10 = k
    # r11 = temporary for index calculations
    # rcx = temporary for index calculations
    # xmm0 = d
    # xmm1 = s
    # xmm2, xmm3 = temporary for calculations
    
    # Outer loop: for (j = 0; j < n; j++)
    xor %r8, %r8        # j = 0
.j_loop:
    cmp %r8, %rdi       # compare j with n
    jle .return_zero    # exit if j >= n
    
    # Calculate index j*n + j
    mov %r8, %r11       # r11 = j
    imul %rdi, %r11     # r11 = j * n
    add %r8, %r11       # r11 = j * n + j
    
    # d = A[j*n + j]
    movsd (%rsi, %r11, 8), %xmm0
    
    # First inner loop: for (k = 0; k < j; k++)
    #   d -= A[j*n + k] * A[j*n + k]
    xor %r10, %r10      # k = 0
.k_loop_1:
    cmp %r10, %r8       # compare k with j
    jle .k_loop_1_done  # exit if k >= j
    
    # Calculate index j*n + k
    mov %r8, %r11
    imul %rdi, %r11
    add %r10, %r11
    
    # d -= A[j*n + k]^2
    movsd (%rsi, %r11, 8), %xmm2
    mulsd %xmm2, %xmm2
    subsd %xmm2, %xmm0
    
    inc %r10
    jmp .k_loop_1
    
.k_loop_1_done:
    # Check if d > 0.0
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0    # compare d with 0.0
    jbe .not_positive       # if d <= 0.0, return j+1
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # A[j*n + j] = d
    mov %r8, %r11
    imul %rdi, %r11
    add %r8, %r11
    movsd %xmm0, (%rsi, %r11, 8)
    
    # Second outer loop: for (i = j+1; i < n; i++)
    lea 1(%r8), %r9     # i = j + 1
.i_loop:
    cmp %r9, %rdi       # compare i with n
    jle .i_loop_done    # exit if i >= n
    
    # Calculate index i*n + j
    mov %r9, %r11
    imul %rdi, %r11
    add %r8, %r11
    
    # s = A[i*n + j]
    movsd (%rsi, %r11, 8), %xmm1
    
    # Second inner loop: for (k = 0; k < j; k++)
    #   s -= A[i*n + k] * A[j*n + k]
    xor %r10, %r10      # k = 0
.k_loop_2:
    cmp %r10, %r8       # compare k with j
    jle .k_loop_2_done  # exit if k >= j
    
    # Calculate index i*n + k
    mov %r9, %r11
    imul %rdi, %r11
    add %r10, %r11
    movsd (%rsi, %r11, 8), %xmm2
    
    # Calculate index j*n + k
    mov %r8, %rcx
    imul %rdi, %rcx
    add %r10, %rcx
    movsd (%rsi, %rcx, 8), %xmm3
    
    # s -= A[i*n + k] * A[j*n + k]
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    
    inc %r10
    jmp .k_loop_2
    
.k_loop_2_done:
    # A[i*n + j] = s / d
    divsd %xmm0, %xmm1
    
    mov %r9, %r11
    imul %rdi, %r11
    add %r8, %r11
    movsd %xmm1, (%rsi, %r11, 8)
    
    inc %r9
    jmp .i_loop
    
.i_loop_done:
    inc %r8
    jmp .j_loop
    
.return_zero:
    xor %rax, %rax
    ret
    
.not_positive:
    mov %r8, %rax
    inc %rax
    ret
