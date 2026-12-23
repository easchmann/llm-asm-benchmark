.globl fft
fft:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Calculate bits (log2(n))
    movq $1, %rax
    xorq %r8, %r8      # r8 = bits
    cmpq %rdi, %rax
    jge .bits_done
.bits_loop:
    shlq $1, %rax
    incq %r8
    cmpq %rdi, %rax
    jl .bits_loop
.bits_done:
    # r8 = bits
    
    # Part 1: Bit Reversal
    xorq %r9, %r9      # r9 = i
.br_loop:
    cmpq %rdi, %r9
    jge .br_done
    
    # Calculate bit-reversed index
    xorq %r10, %r10    # r10 = r (reversed index)
    xorq %r11, %r11    # r11 = b
.br_bit_loop:
    cmpq %r8, %r11
    jge .br_bit_done
    
    # Check if bit b of i is set
    btq %r11, %r9      # Test bit at position r11 in r9
    jnc .br_bit_skip
    
    # Bit is set, set it at position (bits - 1 - b)
    movq %r8, %rax
    subq $1, %rax
    subq %r11, %rax
    btsq %rax, %r10    # Set bit at position rax in r10
    
.br_bit_skip:
    incq %r11
    jmp .br_bit_loop
    
.br_bit_done:
    # r10 = reversed index
    # Copy x[2*i] and x[2*i+1] to y[2*r10] and y[2*r10+1]
    movq %r9, %rax
    shlq $4, %rax      # rax = i * 16 (2 doubles per complex, 8 bytes each)
    movq %r10, %r11
    shlq $4, %r11      # r11 = r10 * 16
    
    # Load from x
    movsd (%rdx, %rax), %xmm0      # real part
    movsd 8(%rdx, %rax), %xmm1     # imag part
    
    # Store to y
    movsd %xmm0, (%rcx, %r11)
    movsd %xmm1, 8(%rcx, %r11)
    
    incq %r9
    jmp .br_loop
    
.br_done:
    # Part 2: FFT Butterflies
    movq $2, %r12         # len = 2
.len_loop:
    cmpq %rdi, %r12
    jg .len_done
    
    # half = len / 2
    movq %r12, %r13
    shrq $1, %r13          # r13 = half
    
    # step = n / len
    movq %rdi, %rax
    xorq %rdx, %rdx        # Clear rdx for unsigned division
    divq %r12              # rax = quotient
    movq %rax, %r14        # r14 = step
    
    xorq %r15, %r15        # s = 0
.s_loop:
    cmpq %rdi, %r15
    jge .s_next_len
    
    xorq %r11, %r11        # j = 0
.j_loop:
    cmpq %r13, %r11
    jge .s_increment
    
    # wr = tw[2 * j * step]
    # wi = tw[2 * j * step + 1]
    movq %r11, %rax
    imulq %r14, %rax       # j * step
    shlq $4, %rax          # * 16 (2 doubles)
    
    movsd (%rsi, %rax), %xmm2      # wr
    movsd 8(%rsi, %rax), %xmm3     # wi
    
    # a = y + 2 * (s + j)
    movq %r15, %rax
    addq %r11, %rax
    shlq $4, %rax          # * 16
    leaq (%rcx, %rax), %r9 # r9 = a
    
    # b = y + 2 * (s + j + half)
    movq %r15, %rax
    addq %r11, %rax
    addq %r13, %rax
    shlq $4, %rax          # * 16
    leaq (%rcx, %rax), %r10 # r10 = b
    
    # Load b[0] and b[1]
    movsd (%r10), %xmm4       # b[0]
    movsd 8(%r10), %xmm5      # b[1]
    
    # tr = wr * b[0] - wi * b[1]
    movsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0        # wr * b[0]
    movsd %xmm3, %xmm1
    mulsd %xmm5, %xmm1        # wi * b[1]
    subsd %xmm1, %xmm0        # wr * b[0] - wi * b[1] = tr
    
    # ti = wr * b[1] + wi * b[0]
    movsd %xmm2, %xmm1
    mulsd %xmm5, %xmm1        # wr * b[1]
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6        # wi * b[0]
    addsd %xmm6, %xmm1        # wr * b[1] + wi * b[0] = ti
    
    # Load a[0] and a[1]
    movsd (%r9), %xmm6        # a[0]
    movsd 8(%r9), %xmm7       # a[1]
    
    # b[0] = a[0] - tr
    movsd %xmm6, %xmm8
    subsd %xmm0, %xmm8
    movsd %xmm8, (%r10)
    
    # b[1] = a[1] - ti
    movsd %xmm7, %xmm8
    subsd %xmm1, %xmm8
    movsd %xmm8, 8(%r10)
    
    # a[0] = a[0] + tr
    addsd %xmm0, %xmm6
    movsd %xmm6, (%r9)
    
    # a[1] = a[1] + ti
    addsd %xmm1, %xmm7
    movsd %xmm7, 8(%r9)
    
    incq %r11
    jmp .j_loop
    
.s_increment:
    addq %r12, %r15            # s += len
    jmp .s_loop
    
.s_next_len:
    shlq $1, %r12              # len *= 2
    jmp .len_loop
    
.len_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
