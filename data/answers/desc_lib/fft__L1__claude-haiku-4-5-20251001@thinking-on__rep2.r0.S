.globl fft

fft:
    # rdi = n
    # rsi = tw
    # rdx = x (input)
    # rcx = y (output)
    
    # Save callee-save registers and move arguments to safe locations
    # (since mul/div will clobber rdx)
    push %r12
    push %r13
    
    mov %rdx, %r12      # r12 = x (base address)
    mov %rcx, %r13      # r13 = y (base address)
    
    # Handle special case n = 1
    cmp $1, %rdi
    je .L_n1
    
    # Compute n/2
    mov %rdi, %r11
    shr $1, %r11        # r11 = n/2
    
    xor %r8, %r8        # k = 0
    
.L_k_loop:
    cmp %rdi, %r8
    jge .L_done
    
    # Zero accumulators for y[k]
    xorpd %xmm0, %xmm0  # sum_real = 0.0
    xorpd %xmm1, %xmm1  # sum_imag = 0.0
    
    xor %r9, %r9        # j = 0
    
.L_j_loop:
    cmp %rdi, %r9
    jge .L_j_done
    
    # Compute m = (j*k) mod n
    mov %r8, %rax
    mul %r9             # rdx:rax = j*k (unsigned multiply)
    div %rdi            # rax = quotient, rdx = (j*k) mod n
    mov %rdx, %r10      # r10 = m
    
    # Load w = tw[m] or -tw[m - n/2] based on value of m
    cmp %r11, %r10
    jge .L_w_neg
    
    # Case: m < n/2, so w = tw[m]
    mov %r10, %rax
    shl $1, %rax        # rax = 2*m (index into double array)
    movsd (%rsi,%rax,8), %xmm2     # w.real = tw[2*m]
    movsd 8(%rsi,%rax,8), %xmm3    # w.imag = tw[2*m+1]
    jmp .L_w_got
    
.L_w_neg:
    # Case: m >= n/2, so w = -tw[m - n/2]
    mov %r10, %rax
    sub %r11, %rax      # rax = m - n/2
    shl $1, %rax        # rax = 2*(m - n/2)
    movsd (%rsi,%rax,8), %xmm2     # load tw[m - n/2].real
    movsd 8(%rsi,%rax,8), %xmm3    # load tw[m - n/2].imag
    
    # Negate both components
    xorpd %xmm4, %xmm4
    subsd %xmm2, %xmm4  # xmm4 = -xmm2
    movsd %xmm4, %xmm2
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4  # xmm4 = -xmm3
    movsd %xmm4, %xmm3
    
.L_w_got:
    # Load x[j] = x[2*j] + i*x[2*j+1]
    mov %r9, %rax
    shl $1, %rax        # rax = 2*j
    movsd (%r12,%rax,8), %xmm4     # x[j].real
    movsd 8(%r12,%rax,8), %xmm5    # x[j].imag
    
    # Compute x[j] * w = (x_r + i*x_i) * (w_r + i*w_i)
    # real = x_r*w_r - x_i*w_i
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6  # xmm6 = x_r * w_r
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7  # xmm7 = x_i * w_i
    subsd %xmm7, %xmm6  # xmm6 = x_r*w_r - x_i*w_i
    
    # imag = x_r*w_i + x_i*w_r
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7  # xmm7 = x_r * w_i
    movsd %xmm5, %xmm8
    mulsd %xmm2, %xmm8  # xmm8 = x_i * w_r
    addsd %xmm8, %xmm7  # xmm7 = x_r*w_i + x_i*w_r
    
    # Accumulate into sum
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    
    inc %r9
    jmp .L_j_loop
    
.L_j_done:
    # Store y[k] = sum_real + i*sum_imag at y[2*k]
    mov %r8, %rax
    shl $1, %rax        # rax = 2*k
    movsd %xmm0, (%r13,%rax,8)     # y[2*k] = sum_real
    movsd %xmm1, 8(%r13,%rax,8)    # y[2*k+1] = sum_imag
    
    inc %r8
    jmp .L_k_loop
    
.L_done:
    pop %r13
    pop %r12
    ret
    
.L_n1:
    # Special case: n = 1, y[0] = x[0]
    movsd (%r12), %xmm0
    movsd 8(%r12), %xmm1
    movsd %xmm0, (%r13)
    movsd %xmm1, 8(%r13)
    pop %r13
    pop %r12
    ret
