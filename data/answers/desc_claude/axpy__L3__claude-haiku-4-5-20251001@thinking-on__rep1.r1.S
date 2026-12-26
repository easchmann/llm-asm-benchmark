.text
.globl axpy
axpy:
    # rdi = n
    # xmm0 = a
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    
    # Test if n <= 0
    test %rdi, %rdi
    jle .L_end
    
    # Broadcast a to ymm0 (all 4 doubles in 256-bit register)
    vbroadcastsd %xmm0, %ymm0
    
    xor %rax, %rax      # i = 0
    
.L_vector_loop:
    # Check if we have at least 4 elements left
    mov %rdi, %r8
    sub %rax, %r8       # r8 = n - i (remaining)
    cmp $4, %r8
    jl .L_scalar_loop
    
    # Process 4 doubles at a time
    vmovupd (%rsi, %rax, 8), %ymm1  # load x[i:i+4]
    vmovupd (%rdx, %rax, 8), %ymm2  # load y[i:i+4]
    vmulpd %ymm0, %ymm1, %ymm1      # x * a
    vaddpd %ymm1, %ymm2, %ymm2      # y + (x * a)
    vmovupd %ymm2, (%rdx, %rax, 8)  # store result
    
    add $4, %rax
    jmp .L_vector_loop
    
.L_scalar_loop:
    # Process remaining elements (0-3)
    cmp %rdi, %rax      # compare rax with rdi
    jge .L_end          # if rax >= rdi, we're done
    
    movsd (%rsi, %rax, 8), %xmm1    # load x[i]
    movsd (%rdx, %rax, 8), %xmm2    # load y[i]
    mulsd %xmm0, %xmm1              # x[i] * a
    addsd %xmm1, %xmm2              # y[i] + x[i] * a
    movsd %xmm2, (%rdx, %rax, 8)    # store y[i]
    
    add $1, %rax
    jmp .L_scalar_loop
    
.L_end:
    ret
