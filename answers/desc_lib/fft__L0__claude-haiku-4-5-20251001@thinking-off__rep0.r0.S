.globl fft

.text
fft:
    # Arguments:
    # rdi = n (number of complex numbers)
    # rsi = tw (twiddle factors, n elements)
    # rdx = x (input, 2*n elements)
    # rcx = y (output, 2*n elements)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = tw
    mov %rdx, %r14        # r14 = x
    mov %rcx, %r15        # r15 = y
    
    # Calculate bits = log2(n)
    xor %r8, %r8          # r8 = bits
    mov $1, %r9
    cmp %r9, %r12
    je .skip_bits_loop
.bits_loop:
    shl $1, %r9
    cmp %r9, %r12
    jle .bits_loop_done
    inc %r8
    jmp .bits_loop
.bits_loop_done:
    # r8 = bits
    
.skip_bits_loop:
    # First loop: bit-reverse copy from x to y
    xor %r10, %r10        # r10 = i
.first_loop:
    cmp %r10, %r12
    jle .first_loop_done
    
    # Calculate reversed index r
    xor %r11, %r11        # r11 = r
    xor %rbx, %rbx        # rbx = b
.reverse_loop:
    cmp %rbx, %r8
    jge .reverse_loop_done
    
    # r |= ((i >> b) & 1) << (bits - 1 - b)
    mov %r10, %rax
    shr %cl, %rax         # This needs cl, let's recalculate
    mov %rbx, %rcx
    mov %r10, %rax
    shr %cl, %rax
    and $1, %rax
    
    mov %r8, %rcx
    sub %rbx, %rcx
    dec %rcx              # rcx = bits - 1 - b
    shl %cl, %rax
    or %rax, %r11
    
    inc %rbx
    jmp .reverse_loop
    
.reverse_loop_done:
    # Copy x[2*i], x[2*i+1] to y[2*r], y[2*r+1]
    mov %r10, %rax
    imul $16, %rax        # rax = 8 * 2 * i (for doubles)
    add %r14, %rax
    
    mov %r11, %rbx
    imul $16, %rbx        # rbx = 8 * 2 * r
    add %r15, %rbx
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd %xmm0, (%rbx)
    movsd %xmm1, 8(%rbx)
    
    inc %r10
    jmp .first_loop
    
.first_loop_done:
    # Second loop: FFT stages
    mov $2, %r10          # len = 2
.stage_loop:
    cmp %r10, %r12
    jl .stage_loop_done
    
    mov %r10, %r11        # half = len / 2
    shr $1, %r11
    
    mov %r12, %rax
    xor %edx, %edx
    mov %r10, %rcx
    div %rcx              # rax = n / len, step in rax
    mov %rax, %r9         # r9 = step
    
    xor %rax, %rax        # s = 0
.s_loop:
    cmp %rax, %r12
    jle .s_loop_done
    
    xor %rbx, %rbx        # j = 0
.j_loop:
    cmp %rbx, %r11
    jge .j_loop_done
    
    # wr = tw[2*j*step], wi = tw[2*j*step+1]
    mov %rbx, %rcx
    imul %r9, %rcx
    imul $16, %rcx        # offset in tw array (8 bytes per double)
    add %r13, %rcx        # rcx points to tw[2*j*step]
    
    movsd (%rcx), %xmm2   # xmm2 = wr
    movsd 8(%rcx), %xmm3  # xmm3 = wi
    
    # a = y + 2*(s+j), b = y + 2*(s+j+half)
    mov %rax, %rcx
    add %rbx, %rcx
    imul $16, %rcx
    add %r15, %rcx        # rcx = a
    
    mov %rcx, %r8
    mov %r11, %rdx
    imul $16, %rdx
    add %rdx, %r8         # r8 = b
    
    # tr = wr*b[0] - wi*b[1]
    # ti = wr*b[1] + wi*b[0]
    movsd (%r8), %xmm4    # xmm4 = b[0]
    movsd 8(%r8), %xmm5   # xmm5 = b[1]
    
    movsd %xmm4, %xmm0
    mulsd %xmm2, %xmm0    # xmm0 = wr*b[0]
    movsd %xmm5, %xmm1
    mulsd %xmm3, %xmm1    # xmm1 = wi*b[1]
    subsd %xmm1, %xmm0    # xmm0 = tr
    
    movsd %xmm5, %xmm1
    mulsd %xmm2, %xmm1    # xmm1 = wr*b[1]
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6    # xmm6 = wi*b[0]
    addsd %xmm6, %xmm1    # xmm1 = ti
    
    # b[0] = a[0] - tr, b[1] = a[1] - ti
    # a[0] = a[0] + tr, a[1] = a[1] + ti
    movsd (%rcx), %xmm4   # xmm4 = a[0]
    movsd 8(%rcx), %xmm5  # xmm5 = a[1]
    
    movsd %xmm4, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rcx)   # a[0] = a[0] + tr
    
    movsd %xmm5, %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, 8(%rcx)  # a[1] = a[1] + ti
    
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    movsd %xmm6, (%r8)    # b[0] = a[0] - tr
    
    movsd %xmm5, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm6, 8(%r8)   # b[1] = a[1] - ti
    
    inc %rbx
    jmp .j_loop
    
.j_loop_done:
    add %r10, %rax
    jmp .s_loop
    
.s_loop_done:
    shl $1, %r10
    jmp .stage_loop
    
.stage_loop_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
