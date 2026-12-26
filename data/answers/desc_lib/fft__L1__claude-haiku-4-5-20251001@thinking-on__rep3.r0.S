.globl fft

fft:
    # rdi = n
    # rsi = tw (twiddle factors)
    # rdx = x (input)
    # rcx = y (output)
    
    cmp $1, %rdi
    je .L_n_eq_1
    
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r14   # r14 = n
    mov %rsi, %r13   # r13 = tw
    mov %rdx, %r12   # r12 = x
    mov %rcx, %r11   # r11 = y
    
    xor %r8, %r8     # r8 = k
    
.L_k_loop:
    cmp %r14, %r8
    jge .L_k_done
    
    xorpd %xmm0, %xmm0  # acc_real = 0
    xorpd %xmm1, %xmm1  # acc_imag = 0
    
    xor %r9, %r9     # r9 = j
    
.L_j_loop:
    cmp %r14, %r9
    jge .L_j_done
    
    # m = (j * k) % n
    mov %r9, %rax
    imul %r8, %rax
    xor %edx, %edx
    div %r14
    mov %rdx, %r10   # r10 = m
    
    # Load x[j]
    mov %r9, %rax
    shl $4, %rax
    movsd (%r12, %rax), %xmm2   # x_real
    movsd 8(%r12, %rax), %xmm3  # x_imag
    
    # Load w(m)
    cmp $0, %r10
    je .L_w_is_one
    
    mov %r14, %rax
    shr $1, %rax     # rax = n/2
    
    cmp %rax, %r10
    jl .L_w_first_half
    
    # w(m) = -tw[m - n/2]
    mov %r10, %rbx
    sub %rax, %rbx
    shl $4, %rbx
    movsd (%r13, %rbx), %xmm4
    movsd 8(%r13, %rbx), %xmm5
    
    # Negate: multiply by -1.0
    movabs $0xbff0000000000000, %rax
    movq %rax, %xmm6
    mulsd %xmm6, %xmm4
    mulsd %xmm6, %xmm5
    jmp .L_w_loaded
    
.L_w_first_half:
    # w(m) = tw[m]
    mov %r10, %rax
    shl $4, %rax
    movsd (%r13, %rax), %xmm4
    movsd 8(%r13, %rax), %xmm5
    jmp .L_w_loaded
    
.L_w_is_one:
    # w(0) = 1.0
    movabs $0x3ff0000000000000, %rax
    movq %rax, %xmm4
    xorpd %xmm5, %xmm5
    
.L_w_loaded:
    # Complex multiplication: (x_real + i*x_imag) * (w_real + i*w_imag)
    # prod_real = x_real * w_real - x_imag * w_imag
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    
    # prod_imag = x_real * w_imag + x_imag * w_real
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    
    # Add to accumulators
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    
    inc %r9
    jmp .L_j_loop
    
.L_j_done:
    # Store y[k]
    mov %r8, %rax
    shl $4, %rax
    movsd %xmm0, (%r11, %rax)
    movsd %xmm1, 8(%r11, %rax)
    
    inc %r8
    jmp .L_k_loop
    
.L_k_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
    
.L_n_eq_1:
    # Special case: n = 1, y[0] = x[0]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
