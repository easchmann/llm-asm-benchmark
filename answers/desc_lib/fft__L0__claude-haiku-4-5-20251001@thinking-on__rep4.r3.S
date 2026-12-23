.globl fft
fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save y pointer in rbx before we clobber rcx
    movq %rcx, %rbx
    
    # Compute bits = log2(n)
    movq $1, %r8
    xorq %r9, %r9
    
    cmpq $1, %rdi
    jle .bits_done
    
.bits_loop:
    addq $1, %r9
    salq $1, %r8
    cmpq %rdi, %r8
    jl .bits_loop
    
.bits_done:
    # r9 = bits, rdi = n, rsi = tw, rdx = x, rbx = y, rcx = y (will be clobbered)
    
    # Bit-reverse copy
    xorq %r10, %r10        # i = 0
    
.bit_rev_i_loop:
    cmpq %rdi, %r10
    jge .bit_rev_done
    
    xorq %r11, %r11        # r = 0
    xorq %r12, %r12        # b = 0
    
.bit_rev_b_loop:
    cmpq %r9, %r12
    jge .bit_rev_b_done
    
    # Extract bit b of i
    movq %r10, %rax
    movb %r12b, %cl
    shrq %cl, %rax
    andq $1, %rax
    
    # Shift to position bits - 1 - b
    movq %r9, %r13
    subq $1, %r13
    subq %r12, %r13
    movb %r13b, %cl
    salq %cl, %rax
    
    orq %rax, %r11
    addq $1, %r12
    jmp .bit_rev_b_loop
    
.bit_rev_b_done:
    # Copy x[2*i] and x[2*i+1] to y[2*r]
    movq %r10, %rax
    salq $4, %rax          # multiply by 16 (2*8 for two doubles)
    movq %r11, %r12
    salq $4, %r12
    
    movsd (%rdx,%rax), %xmm0
    movsd 8(%rdx,%rax), %xmm1
    movsd %xmm0, (%rbx,%r12)
    movsd %xmm1, 8(%rbx,%r12)
    
    addq $1, %r10
    jmp .bit_rev_i_loop
    
.bit_rev_done:
    # Restore y pointer to rcx for FFT loop
    movq %rbx, %rcx
    
    # FFT stages
    movq $2, %r14          # len = 2
    
.len_loop:
    cmpq %rdi, %r14
    jg .len_loop_done
    
    # half = len / 2
    movq %r14, %r15
    shrq $1, %r15
    
    # step = n / len
    movq %rdi, %rax
    xorq %rdx, %rdx
    movq %r14, %r13
    divq %r13
    movq %rax, %r13
    
    # s loop
    xorq %r10, %r10        # s = 0
    
.s_loop:
    cmpq %rdi, %r10
    jge .s_loop_done
    
    # j loop
    xorq %r11, %r11        # j = 0
    
.j_loop:
    cmpq %r15, %r11
    jge .j_loop_done
    
    # Get twiddle factor
    movq %r11, %rax
    imulq %r13, %rax
    salq $4, %rax
    
    movsd (%rsi,%rax), %xmm0
    movsd 8(%rsi,%rax), %xmm1
    
    # Get indices for a and b
    movq %r10, %rax
    addq %r11, %rax
    salq $4, %rax
    movq %rax, %r12
    
    movq %r10, %rax
    addq %r11, %rax
    addq %r15, %rax
    salq $4, %rax
    movq %rax, %r8
    
    # Load values
    movsd (%rcx,%r12), %xmm2
    movsd 8(%rcx,%r12), %xmm3
    movsd (%rcx,%r8), %xmm4
    movsd 8(%rcx,%r8), %xmm5
    
    # Compute tr = wr*b[0] - wi*b[1]
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    
    # Compute ti = wr*b[1] + wi*b[0]
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm1, %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm7
    
    # Update b[0] = a[0] - tr
    movsd %xmm2, %xmm9
    subsd %xmm6, %xmm9
    movsd %xmm9, (%rcx,%r8)
    
    # Update b[1] = a[1] - ti
    movsd %xmm3, %xmm9
    subsd %xmm7, %xmm9
    movsd %xmm9, 8(%rcx,%r8)
    
    # Update a[0] = a[0] + tr
    addsd %xmm6, %xmm2
    movsd %xmm2, (%rcx,%r12)
    
    # Update a[1] = a[1] + ti
    addsd %xmm7, %xmm3
    movsd %xmm3, 8(%rcx,%r12)
    
    addq $1, %r11
    jmp .j_loop
    
.j_loop_done:
    addq %r14, %r10
    jmp .s_loop
    
.s_loop_done:
    salq $1, %r14
    jmp .len_loop
    
.len_loop_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
