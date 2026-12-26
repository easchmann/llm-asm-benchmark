.text
.globl fft

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    
    # Save arguments
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = tw
    movq %rdx, %r14        # r14 = x
    movq %rcx, %r15        # r15 = y
    
    # Calculate bits = log2(n)
    movq $1, %rax
    xorq %r8, %r8          # r8 = bits
    
.bit_loop:
    cmpq %r12, %rax
    jge .bit_loop_end
    incq %r8
    shlq $1, %rax
    jmp .bit_loop
    
.bit_loop_end:
    # r8 now contains bits = log2(n)
    
    # First loop: bit-reversal permutation
    xorq %rbx, %rbx        # rbx = i
    
.bit_rev_loop:
    cmpq %r12, %rbx
    jge .bit_rev_end
    
    # Calculate bit-reversed index r
    movq %rbx, %rax        # rax = i
    xorq %r9, %r9          # r9 = r (reversed)
    xorq %r10, %r10        # r10 = b
    
.reverse_bits_loop:
    cmpq %r8, %r10
    jge .reverse_bits_end
    
    # Get bit b of i
    movq %rax, %r11
    movb %r10b, %cl
    shrq %cl, %r11
    andq $1, %r11
    
    # Get position bits - 1 - b
    movq %r8, %rcx
    subq $1, %rcx
    subq %r10, %rcx
    
    # Shift and OR into r
    shlq %cl, %r11
    orq %r11, %r9
    
    incq %r10
    jmp .reverse_bits_loop
    
.reverse_bits_end:
    # Copy x[2*i] and x[2*i+1] to y[2*r] and y[2*r+1]
    movq %rbx, %rax
    shlq $4, %rax          # rax = i * 16 (2 doubles = 16 bytes)
    movq %r9, %rsi
    shlq $4, %rsi          # rsi = r * 16
    
    movsd (%r14, %rax), %xmm0
    movsd %xmm0, (%r15, %rsi)
    movsd 8(%r14, %rax), %xmm0
    movsd %xmm0, 8(%r15, %rsi)
    
    incq %rbx
    jmp .bit_rev_loop
    
.bit_rev_end:
    # Second loop: FFT iterations
    movq $2, %r8           # r8 = len
    
.fft_len_loop:
    cmpq %r12, %r8
    jg .fft_done
    
    # half = len / 2
    movq %r8, %r9
    shrq $1, %r9           # r9 = half
    
    # step = n / len
    movq %r12, %rax
    movq %r8, %rcx
    xorq %rdx, %rdx
    divq %rcx
    movq %rax, %r10        # r10 = step
    
    # s loop
    xorq %r11, %r11        # r11 = s
    
.fft_s_loop:
    cmpq %r12, %r11
    jge .fft_s_loop_end
    
    # j loop
    xorq %rbx, %rbx        # rbx = j
    
.fft_j_loop:
    cmpq %r9, %rbx
    jge .fft_j_loop_end
    
    # wr = tw[2 * j * step]
    # wi = tw[2 * j * step + 1]
    movq %rbx, %rax
    imulq %r10, %rax       # rax = j * step
    shlq $4, %rax          # rax *= 16 (2 doubles per complex)
    
    movsd (%r13, %rax), %xmm0         # xmm0 = wr
    movsd 8(%r13, %rax), %xmm1     # xmm1 = wi
    
    # a = y + 2 * (s + j)
    # b = y + 2 * (s + j + half)
    movq %r11, %rax
    addq %rbx, %rax        # rax = s + j
    movq %rax, %rcx
    addq %r9, %rcx         # rcx = s + j + half
    
    shlq $4, %rax          # rax *= 16
    shlq $4, %rcx          # rcx *= 16
    
    # Load a and b values
    movsd (%r15, %rax), %xmm2         # xmm2 = a[0]
    movsd 8(%r15, %rax), %xmm3     # xmm3 = a[1]
    movsd (%r15, %rcx), %xmm4         # xmm4 = b[0]
    movsd 8(%r15, %rcx), %xmm5     # xmm5 = b[1]
    
    # Calculate tr = wr * b[0] - wi * b[1]
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6               # xmm6 = wr * b[0]
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7               # xmm7 = wi * b[1]
    subsd %xmm7, %xmm6               # xmm6 = tr
    
    # Calculate ti = wr * b[1] + wi * b[0]
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7               # xmm7 = wr * b[1]
    movsd %xmm1, %xmm8
    mulsd %xmm4, %xmm8               # xmm8 = wi * b[0]
    addsd %xmm8, %xmm7               # xmm7 = ti
    
    # b[0] = a[0] - tr
    movsd %xmm2, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm8, (%r15, %rcx)
    
    # b[1] = a[1] - ti
    movsd %xmm3, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm8, 8(%r15, %rcx)
    
    # a[0] = a[0] + tr
    addsd %xmm6, %xmm2
    movsd %xmm2, (%r15, %rax)
    
    # a[1] = a[1] + ti
    addsd %xmm7, %xmm3
    movsd %xmm3, 8(%r15, %rax)
    
    incq %rbx
    jmp .fft_j_loop
    
.fft_j_loop_end:
    addq %r8, %r11
    jmp .fft_s_loop
    
.fft_s_loop_end:
    shlq $1, %r8
    jmp .fft_len_loop
    
.fft_done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
