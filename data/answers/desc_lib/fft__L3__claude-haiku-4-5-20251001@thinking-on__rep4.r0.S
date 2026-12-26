.globl fft

fft:
    # rdi = n (number of complex numbers)
    # rsi = tw (twiddle factors, n/2 complex numbers)
    # rdx = x (input, n complex numbers)
    # rcx = y (output, n complex numbers)
    
    # Special case: n = 1
    cmp $1, %rdi
    jne .general_case
    
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
    
.general_case:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12   # r12 = n
    mov %rsi, %r13   # r13 = tw
    mov %rdx, %r14   # r14 = x
    mov %rcx, %r15   # r15 = y
    
    # For each output element y[k]
    xor %r8, %r8     # k = 0
    
.k_loop:
    cmp %r12, %r8
    jge .k_loop_done
    
    # Initialize accumulator to 0+0i
    xorpd %xmm0, %xmm0  # sum_real
    xorpd %xmm1, %xmm1  # sum_imag
    
    # For each input element x[j]
    xor %r9, %r9     # j = 0
    
.j_loop:
    cmp %r12, %r9
    jge .j_loop_done
    
    # Load x[j]
    mov %r9, %rax
    shl $1, %rax
    movsd 0(%r14, %rax, 8), %xmm2  # x_real
    movsd 8(%r14, %rax, 8), %xmm3  # x_imag
    
    # Compute m = (j * k) mod n
    mov %r9, %rax
    mulq %r8             # rdx:rax = j*k
    mov %r12, %rbx
    divq %rbx            # rdx = (j*k) mod n
    mov %edx, %r10d      # r10 = m
    
    # Get twiddle factor for index m
    mov %r12, %rax
    shr $1, %rax         # rax = n/2
    cmp %rax, %r10
    jl .m_in_first_half
    
    # m >= n/2: use -tw[m - n/2]
    sub %eax, %r10d      # r10 = m - n/2
    mov %r10, %rax
    shl $1, %rax
    movsd 0(%r13, %rax, 8), %xmm4  # real part of tw[m - n/2]
    movsd 8(%r13, %rax, 8), %xmm5  # imag part of tw[m - n/2]
    
    # Negate to get -tw[m - n/2]
    xorpd %xmm6, %xmm6
    subsd %xmm4, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    movapd %xmm6, %xmm4
    movapd %xmm7, %xmm5
    
    jmp .apply_twiddle
    
.m_in_first_half:
    # m < n/2: use tw[m]
    mov %r10, %rax
    shl $1, %rax
    movsd 0(%r13, %rax, 8), %xmm4  # real
    movsd 8(%r13, %rax, 8), %xmm5  # imag
    
.apply_twiddle:
    # Multiply x[j] = (x_real, x_imag) by tw = (tw_real, tw_imag)
    # result = x_real*tw_real - x_imag*tw_imag + i(x_real*tw_imag + x_imag*tw_real)
    
    movapd %xmm2, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm4, %xmm6   # x_real * tw_real
    mulsd %xmm5, %xmm7   # x_imag * tw_imag
    subsd %xmm7, %xmm6   # result_real = x_real*tw_real - x_imag*tw_imag
    
    movapd %xmm2, %xmm7
    movapd %xmm3, %xmm8
    mulsd %xmm5, %xmm7   # x_real * tw_imag
    mulsd %xmm4, %xmm8   # x_imag * tw_real
    addsd %xmm8, %xmm7   # result_imag = x_real*tw_imag + x_imag*tw_real
    
    # Add to accumulator
    addsd %xmm6, %xmm0   # sum_real += result_real
    addsd %xmm7, %xmm1   # sum_imag += result_imag
    
    inc %r9
    jmp .j_loop
    
.j_loop_done:
    # Store y[k]
    mov %r8, %rax
    shl $1, %rax
    movsd %xmm0, 0(%r15, %rax, 8)  # y_real
    movsd %xmm1, 8(%r15, %rax, 8)  # y_imag
    
    inc %r8
    jmp .k_loop
    
.k_loop_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
