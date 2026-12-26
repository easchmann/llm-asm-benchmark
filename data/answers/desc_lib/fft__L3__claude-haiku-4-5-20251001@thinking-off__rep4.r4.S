.globl fft

.section .text
fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = tw
    mov %rdx, %r14          # r14 = x
    mov %rcx, %r15          # r15 = y
    
    cmp $1, %r12
    jne .Ln_gt_1
    
    # n == 1: copy x[0] to y[0]
    movsd (%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, (%r15)
    movsd %xmm1, 8(%r15)
    jmp .Ldone
    
.Ln_gt_1:
    # Bit-reversal permutation
    xor %rbx, %rbx          # rbx = i
    
.Lbit_rev_loop:
    cmp %r12, %rbx
    jge .Lbit_rev_done
    
    # Compute bit-reversed index of i with respect to n
    mov %rbx, %rax          # rax = i
    xor %rcx, %rcx          # rcx = reversed
    mov %r12, %r8           # r8 = n
    
.Lbit_rev_bits:
    cmp $1, %r8
    jle .Lbit_rev_bits_done
    
    shr $1, %r8             # n >>= 1
    mov %rax, %r9
    and $1, %r9             # r9 = lowest bit of i
    shl %rcx                # reversed <<= 1
    or %r9, %rcx            # reversed |= bit
    shr %rax                # i >>= 1
    jmp .Lbit_rev_bits
    
.Lbit_rev_bits_done:
    # Copy x[i] to y[reversed(i)]
    mov %rbx, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm0
    movsd 8(%r14, %rax), %xmm1
    
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, 8(%r15, %rax)
    
    inc %rbx
    jmp .Lbit_rev_loop
    
.Lbit_rev_done:
    # Cooley-Tukey FFT stages
    mov $1, %rbx            # rbx = m (butterfly size)
    
.Lstage_loop:
    cmp %r12, %rbx
    jge .Ldone
    
    mov %rbx, %r8
    shl $1, %r8             # r8 = 2*m (group size)
    
    xor %r10, %r10          # r10 = k (group index)
    
.Lgroup_loop:
    cmp %r12, %r10
    jge .Lstage_next
    
    xor %r9, %r9            # r9 = j (butterfly within group)
    
.Lbutterfly_loop:
    cmp %rbx, %r9
    jge .Lgroup_next
    
    # Compute twiddle factor index: tw_idx = j * (n / (2*m))
    mov %r8, %rax
    xor %rcx, %rcx          # rcx = bit count (log2(2*m))
    
.Lcount_bits:
    cmp $1, %rax
    je .Lcount_bits_done
    shr $1, %rax
    inc %rcx
    jmp .Lcount_bits
    
.Lcount_bits_done:
    # rcx now has log2(2*m)
    mov %r12, %rax
    mov %cl, %r11b
    shr %r11b, %rax         # rax = n >> log2(2*m) = stride
    
    # tw_idx = j * stride
    mov %r9, %r11
    imul %rax, %r11         # r11 = j * stride
    
    # Load twiddle factor
    mov %r11, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm4   # tw_real
    movsd 8(%r13, %rax), %xmm5  # tw_imag
    
    # Compute even and odd indices
    mov %r10, %r11
    add %r9, %r11           # r11 = k + j (even index)
    mov %r11, %rcx
    add %rbx, %rcx          # rcx = k + j + m (odd index)
    
    # Load y[k+j]
    mov %r11, %rax
    shl $3, %rax
    movsd (%r15, %rax), %xmm0   # y_even_real
    movsd 8(%r15, %rax), %xmm1  # y_even_imag
    
    # Load y[k+j+m]
    mov %rcx, %rax
    shl $3, %rax
    movsd (%r15, %rax), %xmm2   # y_odd_real
    movsd 8(%r15, %rax), %xmm3  # y_odd_imag
    
    # Multiply y_odd * twiddle: (a + bi)(c + di) = ac-bd + (ad+bc)i
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6         # y_odd_real * tw_real
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7         # y_odd_imag * tw_imag
    subsd %xmm7, %xmm6         # real = y_odd_real*tw_real - y_odd_imag*tw_imag
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7         # y_odd_real * tw_imag
    movsd %xmm3, %xmm8
    mulsd %xmm4, %xmm8         # y_odd_imag * tw_real
    addsd %xmm8, %xmm7         # imag = y_odd_real*tw_imag + y_odd_imag*tw_real
    
    # Butterfly
    movsd %xmm0, %xmm8
    subsd %xmm6, %xmm8         # temp_odd_real = y_even_real - product_real
    
    movsd %xmm1, %xmm9
    subsd %xmm7, %xmm9         # temp_odd_imag = y_even_imag - product_imag
    
    addsd %xmm6, %xmm0         # y_even_real = y_even_real + product_real
    addsd %xmm7, %xmm1         # y_even_imag = y_even_imag + product_imag
    
    # Store results
    mov %r11, %rax
    shl $3, %rax
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, 8(%r15, %rax)
    
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm8, (%r15, %rax)
    movsd %xmm9, 8(%r15, %rax)
    
    inc %r9
    jmp .Lbutterfly_loop
    
.Lgroup_next:
    add %r8, %r10
    jmp .Lgroup_loop
    
.Lstage_next:
    shl $1, %rbx
    jmp .Lstage_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
