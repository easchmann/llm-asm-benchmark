.globl fft
fft:
    # Arguments:
    # rdi = n (number of complex numbers)
    # rsi = tw (twiddle factors)
    # rdx = x (input)
    # rcx = y (output)
    
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Compute bits = number of bits needed to represent n-1
    mov $0, %r8          # bits = 0
    mov $1, %r9          # temp = 1
    
.compute_bits:
    cmp %r9, %rdi        # temp >= n?
    jge .bits_computed
    inc %r8              # bits++
    shl $1, %r9          # temp *= 2
    jmp .compute_bits
    
.bits_computed:
    # r8 = bits
    
    # Phase 1: Bit-reversal permutation
    # for (long i = 0; i < n; i++)
    
    xor %r9, %r9         # i = 0
    
.bit_reverse_loop:
    cmp %rdi, %r9        # i < n?
    jge .bit_reverse_done
    
    # Compute bit-reversed index r
    xor %r10, %r10       # r = 0
    xor %r11, %r11       # b = 0
    
.bit_reverse_inner:
    cmp %r8, %r11        # b < bits?
    jge .bit_reverse_computed
    
    # Compute ((i >> b) & 1) << (bits - 1 - b)
    mov %r9, %rax        # i
    mov %r11, %rcx       # b
    shr %cl, %rax        # i >> b
    and $1, %rax         # (i >> b) & 1
    
    # Compute bits - 1 - b
    mov %r8, %r12        # bits
    sub %r11, %r12       # bits - b
    dec %r12             # bits - 1 - b
    mov %r12, %rcx
    shl %cl, %rax        # ((i >> b) & 1) << (bits - 1 - b)
    
    or %rax, %r10        # r |= ...
    
    inc %r11
    jmp .bit_reverse_inner
    
.bit_reverse_computed:
    # Copy x[2*i] to y[2*r]
    # Byte offsets: 16*i and 16*r
    
    mov %r9, %rax        # i
    shl $4, %rax         # 16*i
    
    movsd (%rdx, %rax), %xmm0    # x[2*i]
    movsd 8(%rdx, %rax), %xmm1   # x[2*i+1]
    
    mov %r10, %rax       # r
    shl $4, %rax         # 16*r
    
    movsd %xmm0, (%rcx, %rax)    # y[2*r] = x[2*i]
    movsd %xmm1, 8(%rcx, %rax)   # y[2*r+1] = x[2*i+1]
    
    inc %r9
    jmp .bit_reverse_loop
    
.bit_reverse_done:
    # Phase 2: FFT butterflies
    # for (long len = 2; len <= n; len *= 2)
    
    mov $2, %r9          # len = 2
    
.len_loop:
    cmp %rdi, %r9        # len <= n?
    jg .fft_done
    
    mov %r9, %r10        # half = len / 2
    shr $1, %r10
    
    # Compute step = n / len
    mov %rdi, %rax
    xor %rdx, %rdx
    div %r9              # rax = n / len
    mov %rax, %r11       # step = n / len
    
    # for (long s = 0; s < n; s += len)
    xor %r12, %r12       # s = 0
    
.s_loop:
    cmp %rdi, %r12       # s < n?
    jge .len_loop_increment
    
    # for (long j = 0; j < half; j++)
    xor %r13, %r13       # j = 0
    
.j_loop:
    cmp %r10, %r13       # j < half?
    jge .s_loop_increment
    
    # Load twiddle factor: wr = tw[2*j*step], wi = tw[2*j*step+1]
    mov %r13, %rax       # j
    imul %r11, %rax      # j * step
    shl $4, %rax         # 16 * (j * step)
    
    movsd (%rsi, %rax), %xmm0    # wr
    movsd 8(%rsi, %rax), %xmm1   # wi
    
    # Compute a = y + 16 * (s + j)
    mov %r12, %rax       # s
    add %r13, %rax       # s + j
    shl $4, %rax         # 16 * (s + j)
    lea (%rcx, %rax), %r14       # a
    
    # Compute b = y + 16 * (s + j + half)
    mov %r12, %rax       # s
    add %r13, %rax       # s + j
    add %r10, %rax       # s + j + half
    shl $4, %rax         # 16 * (s + j + half)
    lea (%rcx, %rax), %r15       # b
    
    # Load b[0] and b[1]
    movsd (%r15), %xmm2  # b[0]
    movsd 8(%r15), %xmm3 # b[1]
    
    # Compute tr = wr * b[0] - wi * b[1]
    movsd %xmm0, %xmm4   # tr = wr
    mulsd %xmm2, %xmm4   # tr = wr * b[0]
    movsd %xmm1, %xmm5   # temp = wi
    mulsd %xmm3, %xmm5   # temp = wi * b[1]
    subsd %xmm5, %xmm4   # tr = tr - temp
    
    # Compute ti = wr * b[1] + wi * b[0]
    movsd %xmm0, %xmm5   # ti = wr
    mulsd %xmm3, %xmm5   # ti = wr * b[1]
    movsd %xmm1, %xmm6   # temp = wi
    mulsd %xmm2, %xmm6   # temp = wi * b[0]
    addsd %xmm6, %xmm5   # ti = ti + temp
    
    # Load a[0] and a[1]
    movsd (%r14), %xmm6  # a[0]
    movsd 8(%r14), %xmm7 # a[1]
    
    # Compute and store butterfly results
    # b[0] = a[0] - tr
    movsd %xmm6, %xmm2   # temp = a[0]
    subsd %xmm4, %xmm2   # temp = a[0] - tr
    movsd %xmm2, (%r15)  # b[0] = a[0] - tr
    
    # b[1] = a[1] - ti
    movsd %xmm7, %xmm2   # temp = a[1]
    subsd %xmm5, %xmm2   # temp = a[1] - ti
    movsd %xmm2, 8(%r15) # b[1] = a[1] - ti
    
    # a[0] = a[0] + tr
    addsd %xmm4, %xmm6   # a[0] = a[0] + tr
    movsd %xmm6, (%r14)  # store a[0]
    
    # a[1] = a[1] + ti
    addsd %xmm5, %xmm7   # a[1] = a[1] + ti
    movsd %xmm7, 8(%r14) # store a[1]
    
    inc %r13             # j++
    jmp .j_loop
    
.s_loop_increment:
    add %r9, %r12        # s += len
    jmp .s_loop
    
.len_loop_increment:
    shl $1, %r9          # len *= 2
    jmp .len_loop
    
.fft_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
