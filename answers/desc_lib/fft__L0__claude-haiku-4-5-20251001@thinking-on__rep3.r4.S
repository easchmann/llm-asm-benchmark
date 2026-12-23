.globl fft
fft:
    # Arguments:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Compute bits = log2(n)
    xor %r8, %r8         # bits = 0
    mov $1, %r9          # temp = 1
    
.compute_bits:
    cmp %rdi, %r9        # temp < n?
    jge .bits_computed
    inc %r8              # bits++
    shl %r9              # temp *= 2
    jmp .compute_bits
    
.bits_computed:
    # r8 = bits
    # Phase 1: Bit-reversal permutation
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
    mov %r11b, %cl       # b
    shr %cl, %rax        # i >> b
    and $1, %rax         # (i >> b) & 1
    
    # Compute bits - 1 - b
    mov %r8, %r12        # bits
    sub %r11, %r12       # bits - b
    dec %r12             # bits - 1 - b
    mov %r12b, %cl
    shl %cl, %rax        # ((i >> b) & 1) << (bits - 1 - b)
    
    or %rax, %r10        # r |= ...
    
    inc %r11
    jmp .bit_reverse_inner
    
.bit_reverse_computed:
    # Copy x[2*i] to y[2*r]
    mov %r9, %rax        # i
    shl $4, %rax         # 16*i
    
    movsd (%rdx, %rax), %xmm0    # x[2*i]
    movsd 8(%rdx, %rax), %xmm1   # x[2*i+1]
    
    mov %r10, %rbx       # r
    shl $4, %rbx         # 16*r
    
    movsd %xmm0, (%rcx, %rbx)    # y[2*r]
    movsd %xmm1, 8(%rcx, %rbx)   # y[2*r+1]
    
    inc %r9
    jmp .bit_reverse_loop
    
.bit_reverse_done:
    # Phase 2: FFT butterflies
    mov $2, %r9          # len = 2
    
.len_loop:
    cmp %rdi, %r9        # len <= n?
    jg .fft_done
    
    mov %r9, %r10        # half = len / 2
    shr %r10
    
    # Compute step = n / len
    mov %rdi, %rax
    xor %rdx, %rdx
    div %r9
    mov %rax, %r11       # step
    
    # for (long s = 0; s < n; s += len)
    xor %r12, %r12       # s = 0
    
.s_loop:
    cmp %rdi, %r12       # s < n?
    jge .len_loop_next
    
    # for (long j = 0; j < half; j++)
    xor %r13, %r13       # j = 0
    
.j_loop:
    cmp %r10, %r13       # j < half?
    jge .s_loop_next
    
    # Load twiddle factor: wr = tw[2*j*step], wi = tw[2*j*step+1]
    mov %r13, %rax
    imul %r11, %rax      # j * step
    shl $4, %rax         # 16 * (j * step)
    
    movsd (%rsi, %rax), %xmm0    # wr
    movsd 8(%rsi, %rax), %xmm1   # wi
    
    # a = y + 2*(s+j), b = y + 2*(s+j+half)
    mov %r12, %rax
    add %r13, %rax       # s + j
    shl $4, %rax
    lea (%rcx, %rax), %r14       # a
    
    mov %r12, %rax
    add %r13, %rax
    add %r10, %rax       # s + j + half
    shl $4, %rax
    lea (%rcx, %rax), %r15       # b
    
    # Load b[0] and b[1]
    movsd (%r15), %xmm2
    movsd 8(%r15), %xmm3
    
    # tr = wr*b[0] - wi*b[1]
    movapd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    
    # ti = wr*b[1] + wi*b[0]
    movapd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movapd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    
    # Load a[0] and a[1]
    movsd (%r14), %xmm6
    movsd 8(%r14), %xmm7
    
    # Store b[0] = a[0] - tr
    movapd %xmm6, %xmm2
    subsd %xmm4, %xmm2
    movsd %xmm2, (%r15)
    
    # Store b[1] = a[1] - ti
    movapd %xmm7, %xmm2
    subsd %xmm5, %xmm2
    movsd %xmm2, 8(%r15)
    
    # Store a[0] = a[0] + tr
    addsd %xmm4, %xmm6
    movsd %xmm6, (%r14)
    
    # Store a[1] = a[1] + ti
    addsd %xmm5, %xmm7
    movsd %xmm7, 8(%r14)
    
    inc %r13
    jmp .j_loop
    
.s_loop_next:
    add %r9, %r12
    jmp .s_loop
    
.len_loop_next:
    shl %r9
    jmp .len_loop
    
.fft_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
