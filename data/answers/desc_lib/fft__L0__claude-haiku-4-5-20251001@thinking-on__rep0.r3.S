.section .text
.globl fft

fft:
    # Arguments: rdi = n, rsi = tw, rdx = x, rcx = y
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save the pointers and n
    movq %rdi, %r12    # r12 = n
    movq %rcx, %r14    # r14 = y
    # rsi = tw, rdx = x
    
    # Calculate bits = ceiling(log2(n))
    xorq %r8, %r8       # r8 = bits = 0
    movq $1, %r9        # r9 = 1
    
.Lcalc_bits:
    cmpq %r12, %r9
    jge .Lcalc_bits_done
    incq %r8
    shlq $1, %r9
    jmp .Lcalc_bits
    
.Lcalc_bits_done:
    # Bit reversal permutation
    xorq %r9, %r9       # r9 = i = 0
    
.Lbit_rev_outer:
    cmpq %r12, %r9
    jge .Lbit_rev_outer_done
    
    # Calculate r = bit_reverse(i, bits)
    xorq %r10, %r10     # r10 = r = 0
    xorq %r11, %r11     # r11 = b = 0
    
.Lbit_rev_inner:
    cmpq %r8, %r11
    jge .Lbit_rev_inner_done
    
    # r |= ((i >> b) & 1) << (bits - 1 - b)
    movq %r9, %rax
    movq %r11, %rcx
    shrq %cl, %rax      # rax = i >> b
    andq $1, %rax
    
    movq %r8, %rcx
    subq %r11, %rcx
    decq %rcx           # rcx = bits - 1 - b
    shlq %cl, %rax
    orq %rax, %r10
    
    incq %r11
    jmp .Lbit_rev_inner
    
.Lbit_rev_inner_done:
    # Copy x[2*i] and x[2*i+1] to y[2*r] and y[2*r+1]
    movq %r9, %rax
    shlq $4, %rax       # Multiply by 16
    movsd (%rdx, %rax), %xmm0
    movsd 8(%rdx, %rax), %xmm1
    
    movq %r10, %rax
    shlq $4, %rax       # Multiply by 16
    movsd %xmm0, (%r14, %rax)
    movsd %xmm1, 8(%r14, %rax)
    
    incq %r9
    jmp .Lbit_rev_outer
    
.Lbit_rev_outer_done:
    # FFT butterflies
    movq $2, %r13       # r13 = len
    
.Llen_loop:
    cmpq %r12, %r13
    jg .Llen_loop_done  # if len > n, we're done
    
    # half = len / 2
    movq %r13, %r11
    shrq $1, %r11
    
    # step = n / len
    movq %r12, %rax     # rax = n
    xorq %rdx, %rdx     # rdx = 0 (upper 64 bits of dividend)
    movq %r13, %rbx     # rbx = len
    divq %rbx           # rax = n / len = step
    movq %rax, %r15     # r15 = step
    
    # s loop
    xorq %r9, %r9       # r9 = s = 0
    
.Ls_loop:
    cmpq %r12, %r9
    jge .Ls_loop_done
    
    # j loop
    xorq %r10, %r10     # r10 = j = 0
    
.Lj_loop:
    cmpq %r11, %r10
    jge .Lj_loop_done
    
    # Load twiddle factors: wr = tw[2*j*step], wi = tw[2*j*step+1]
    movq %r10, %rax
    imulq %r15, %rax    # rax = j * step
    shlq $4, %rax       # Multiply by 16
    movsd (%rsi, %rax), %xmm2    # wr
    movsd 8(%rsi, %rax), %xmm3   # wi
    
    # Calculate pointers: a = y + 2*(s+j), b = y + 2*(s+j+half)
    movq %r9, %rax
    addq %r10, %rax     # rax = s + j
    shlq $4, %rax       # Multiply by 16
    movq %r14, %r8
    addq %rax, %r8      # r8 = a
    
    movq %r9, %rax
    addq %r10, %rax
    addq %r11, %rax     # rax = s + j + half
    shlq $4, %rax       # Multiply by 16
    movq %r14, %rbx
    addq %rax, %rbx     # rbx = b
    
    # Load a[0], a[1], b[0], b[1]
    movsd (%r8), %xmm0      # a[0]
    movsd 8(%r8), %xmm1     # a[1]
    movsd (%rbx), %xmm4     # b[0]
    movsd 8(%rbx), %xmm5    # b[1]
    
    # tr = wr * b[0] - wi * b[1]
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    
    # ti = wr * b[1] + wi * b[0]
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm7
    
    # b[0] = a[0] - tr
    movsd %xmm0, %xmm10
    subsd %xmm6, %xmm10
    movsd %xmm10, (%rbx)
    
    # b[1] = a[1] - ti
    movsd %xmm1, %xmm10
    subsd %xmm7, %xmm10
    movsd %xmm10, 8(%rbx)
    
    # a[0] = a[0] + tr
    addsd %xmm6, %xmm0
    movsd %xmm0, (%r8)
    
    # a[1] = a[1] + ti
    addsd %xmm7, %xmm1
    movsd %xmm1, 8(%r8)
    
    incq %r10
    jmp .Lj_loop
    
.Lj_loop_done:
    addq %r13, %r9      # s += len
    jmp .Ls_loop
    
.Ls_loop_done:
    shlq $1, %r13       # len *= 2
    jmp .Llen_loop
    
.Llen_loop_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
