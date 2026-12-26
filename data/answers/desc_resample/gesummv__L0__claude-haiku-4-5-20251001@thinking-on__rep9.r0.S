.globl gesummv
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    xor r10, r10        # i = 0
    
    # Outer loop: for each row i
.L_outer_loop:
    cmp r10, rdi        # Compare i with n (computes i - n)
    jge .L_done         # Jump if i >= n
    
    # Initialize accumulators for tmp[i] and y[i]
    pxor xmm2, xmm2     # xmm2 = 0.0 (accumulator for tmp row sum)
    pxor xmm3, xmm3     # xmm3 = 0.0 (accumulator for y row sum)
    
    xor r11, r11        # j = 0
    
    # Inner loop: for each column j
.L_inner_loop:
    cmp r11, rdi        # Compare j with n
    jge .L_inner_done   # Jump if j >= n
    
    # Calculate row-major index: i*n + j
    mov rax, r10        # rax = i
    imul rax, rdi       # rax = i * n
    add rax, r11        # rax = i * n + j
    
    # Load A[i*n+j] and x[j], compute A[i*n+j] * x[j]
    movsd xmm4, [rsi + rax*8]   # xmm4 = A[i*n+j]
    movsd xmm5, [r8 + r11*8]    # xmm5 = x[j]
    mulsd xmm4, xmm5            # xmm4 = A[i*n+j] * x[j]
    addsd xmm2, xmm4            # tmp_sum += A[i*n+j] * x[j]
    
    # Load B[i*n+j], compute B[i*n+j] * x[j]
    movsd xmm4, [rdx + rax*8]   # xmm4 = B[i*n+j]
    mulsd xmm4, xmm5            # xmm4 = B[i*n+j] * x[j]
    addsd xmm3, xmm4            # y_sum += B[i*n+j] * x[j]
    
    inc r11             # j++
    jmp .L_inner_loop
    
.L_inner_done:
    # Store tmp[i]
    movsd [rcx + r10*8], xmm2
    
    # Compute y[i] = alpha * tmp[i] + beta * y_intermediate[i]
    movsd xmm4, xmm0    # xmm4 = alpha
    mulsd xmm4, xmm2    # xmm4 = alpha * tmp[i]
    
    movsd xmm5, xmm1    # xmm5 = beta
    mulsd xmm5, xmm3    # xmm5 = beta * y_intermediate[i]
    
    addsd xmm4, xmm5    # xmm4 = alpha * tmp[i] + beta * y_intermediate[i]
    
    # Store y[i]
    movsd [r9 + r10*8], xmm4
    
    inc r10             # i++
    jmp .L_outer_loop
    
.L_done:
    ret
