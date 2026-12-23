.globl bicg
bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8 = q (double *)
    # r9 = p (const double *)
    # 16(%rbp) = r (const double *) after prologue
    
    push %rbp
    mov %rsp, %rbp
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0  # xmm0 = 0.0
    xor %rax, %rax      # rax = 0 (counter)
    
.L_init_s:
    cmp %rax, %rdi       # Compare counter with m
    jle .L_init_done     # Exit if counter >= m
    movsd %xmm0, (%rcx, %rax, 8)  # s[counter] = 0.0
    add $1, %rax
    jmp .L_init_s
    
.L_init_done:
    xor %r10, %r10       # r10 = i = 0
    
.L_row_loop:
    cmp %r10, %rsi       # Compare row counter with n
    jle .L_exit          # Exit if i >= n
    
    # Compute q[i] = sum of A[i][j] * p[j]
    xorpd %xmm1, %xmm1   # xmm1 = sum = 0.0
    xor %r11, %r11       # r11 = j = 0
    
.L_sum_loop:
    cmp %r11, %rdi       # Compare column counter with m
    jle .L_sum_done      # Exit if j >= m
    
    # Calculate linear index for A[i*m + j]
    mov %r10, %rax       # rax = i
    imul %rdi, %rax      # rax = i * m
    add %r11, %rax       # rax = i * m + j
    
    # Accumulate sum = sum + A[i][j] * p[j]
    movsd (%rdx, %rax, 8), %xmm2  # xmm2 = A[i*m + j]
    movsd (%r9, %r11, 8), %xmm3   # xmm3 = p[j]
    mulsd %xmm3, %xmm2            # xmm2 = A[i*m + j] * p[j]
    addsd %xmm2, %xmm1            # xmm1 += xmm2
    
    add $1, %r11
    jmp .L_sum_loop
    
.L_sum_done:
    # Store q[i] = sum
    movsd %xmm1, (%r8, %r10, 8)
    
    # Load r[i]
    mov 16(%rbp), %rax   # rax = pointer to r array
    movsd (%rax, %r10, 8), %xmm4  # xmm4 = r[i]
    
    # Update s[j] for all j
    xor %r11, %r11       # r11 = j = 0
    
.L_s_loop:
    cmp %r11, %rdi       # Compare column counter with m
    jle .L_s_done        # Exit if j >= m
    
    # Calculate linear index for A[i*m + j]
    mov %r10, %rax       # rax = i
    imul %rdi, %rax      # rax = i * m
    add %r11, %rax       # rax = i * m + j
    
    # Update s[j] = s[j] + r[i] * A[i*m + j]
    movsd (%rdx, %rax, 8), %xmm2  # xmm2 = A[i*m + j]
    mulsd %xmm4, %xmm2            # xmm2 = r[i] * A[i*m + j]
    
    movsd (%rcx, %r11, 8), %xmm3  # xmm3 = s[j]
    addsd %xmm2, %xmm3            # xmm3 = s[j] + r[i] * A[i*m + j]
    movsd %xmm3, (%rcx, %r11, 8)  # s[j] = xmm3
    
    add $1, %r11
    jmp .L_s_loop
    
.L_s_done:
    add $1, %r10
    jmp .L_row_loop
    
.L_exit:
    pop %rbp
    ret
