    .text
    .globl fft
    .type fft, @function

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # %rdi = n, %rsi = tw, %rdx = x, %rcx = y
    # Save to callee-saved
    movq    %rsi, %r8      # r8 = tw
    movq    %rdx, %r9      # r9 = x
    movq    %rcx, %r10     # r10 = y

    # Compute bits = log2(n)
    # n is power of 2 and at least 1
    movq    %rdi, %r11
    decq    %r11
    bsrl    %r11, %r11     # bits = log2(n)

    # r11 = bits

    # Bit-reversal permutation
    # If bits == 0 (n == 1), just copy x[0] to y[0]
    testq   %r11, %r11
    jne     .Lbitrev_loop

    # n == 1 case
    movlpd  (%r9), %xmm0
    movhpd  (%r9), %xmm1
    movlpd  %xmm0, (%r10)
    movhpd  %xmm1, (%r10)
    jmp     .Lfft_done

.Lbitrev_loop:
    movq    $0, %r12         # r12 = i
.Lbitrev_i_loop:
    # r12 = i, r11 = bits
    # Compute bit-reversal of i
    movq    %r12, %rax
    movq    %r11, %rcx       # rcx = bits for shift computation
    movq    $0, %rdx         # rdx = reversed bits
    movq    $0, %rbx         # rbx = bit position b

.Lbitrev_bit_loop:
    # Extract bit b from i, set it at position (bits - 1 - b) in result
    movq    %r12, %rax
    shlq    %rbx, %rax       # rax = i << b
    andq    $1, %rax         # rax = (i >> b) & 1 (since we shift left, bit 0 of result is bit b of i)
    # Wait, that's wrong. Let me reconsider.
    # We want bit b of i: (i >> b) & 1
    # Then set it at position (bits-1-b) in result

    # Let me redo this properly
    movq    %r12, %rax
    shrq    %rbx, %rax       # rax = i >> b
    andq    $1, %rax         # rax = (i >> b) & 1

    # Now shift left by (bits - 1 - b)
    # Compute shift amount
    movq    %r11, %rcx
    decq    %rcx             # rcx = bits - 1
    subq    %rbx, %rcx       # rcx = bits - 1 - b

    testq   %rcx, %rcx
    jle     .Lbitrev_bit_noshift

    shlq    %rcx, %rax       # rax = ((i >> b) & 1) << (bits - 1 - b)

.Lbitrev_bit_noshift:
    orq     %rax, %rdx       # rdx |= bit

    incq    %rbx
    cmpq    %r11, %rbx       # compare b with bits
    jl      .Lbitrev_bit_loop

    # rdx = reversed index r
    # Copy x[2*i] and x[2*i+1] to y[2*r] and y[2*r+1]
    # Byte offset for x: 16 * i
    # Byte offset for y: 16 * r

    movq    %r12, %rax
    shlq    $4, %rax         # rax = 16 * i (since complex = 16 bytes)
    # Wait, each complex number is 2 doubles = 16 bytes. Index 2*j is real, 2*j+1 is imaginary.
    # So element i in the array of n complex numbers is at byte offset 16*i.
    # But x has 2*n doubles, so complex number j is at x[2*j] (real) and x[2*j+1] (imag).
    # Byte offset for complex number i: 16 * i

    movq    %r12, %rax
    imulq   $16, %rax        # rax = 16 * i

    movq    %rdx, %rcx
    imulq   $16, %rcx        # rcx = 16 * r

    # Load complex number i from x
    movlpd  (%r9, %rax), %xmm0    # real part
    movhpd  8(%r9, %rax), %xmm1   # imaginary part

    # Store to y at position r
    movlpd  %xmm0, (%r10, %rcx)
    movhpd  %xmm1, 8(%r10, %rcx)

    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lbitrev_i_loop

.Lfft_done:
    # FFT butterflies
    # len starts at 2, doubles until len > n
    movq    $2, %r12         # r12 = len
    cmpq    %rdi, %r12
    jg      .Lfft_exit

.Lfft_len_loop:
    # r12 = len
    movq    %r12, %rax
    shrq    $1, %rax
    movq    %rax, %r13       # r13 = half = len / 2

    # step = n / len
    # Use division. n is in %rdi, len is in %r12
    xorq    %rdx, %rdx
    movq    %rdi, %rax
    divq    %r12
    movq    %rax, %r14       # r14 = step

    # s loop: s = 0, len, 2*len, ... < n
    movq    $0, %r15         # r15 = s
.Lfft_s_loop:
    # j loop: j = 0 to half-1
    movq    $0, %r11         # r11 = j
.Lfft_j_loop:
    # r11 = j, r15 = s, r13 = half, r14 = step, r8 = tw, r10 = y
    # tw offset = 16 * j * step
    movq    %r11, %rax
    imulq   %r14, %rax
    imulq   $16, %rax        # rax = 16 * j * step

    # a offset = 16 * (s + j)
    movq    %r15, %rcx
    addq    %r11, %rcx
    imulq   $16, %rcx        # rcx = 16 * (s + j)

    # b offset = 16 * (s + j + half)
    movq    %r15, %rdx
    addq    %r11, %rdx
    addq    %r13, %rdx
    imulq   $16, %rdx        # rdx = 16 * (s + j + half)

    # Load wr, wi from tw
    movlpd  (%r8, %rax), %xmm0      # wr
    movhpd  8(%r8, %rax), %xmm1     # wi

    # Load a0, a1
    movlpd  (%r10, %rcx), %xmm2     # a0
    movhpd  8(%r10, %rcx), %xmm3    # a1

    # Load b0, b1
    movlpd  (%r10, %rdx), %xmm4     # b0
    movhpd  8(%r10, %rdx), %xmm5    # b1

    # tr = wr*b0 - wi*b1
    movlpd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6            # wr*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7            # wi*b1
    subsd   %xmm7, %xmm6            # tr = wr*b0 - wi*b1

    # ti = wr*b1 + wi*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm0, %xmm7            # wr*b1
    movlpd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5            # wi*b0
    addsd   %xmm5, %xmm7            # ti = wr*b1 + wi*b0

    # new_b0 = a0 - tr
    movlpd  %xmm2, %xmm4
    subsd   %xmm6, %xmm4

    # new_b1 = a1 - ti
    movlpd  %xmm3, %xmm5
    subsd   %xmm7, %xmm5

    # new_a0 = a0 + tr
    addsd   %xmm6, %xmm2

    # new_a1 = a1 + ti
    addsd   %xmm7, %xmm3

    # Store new_b
    movlpd  %xmm4, (%r10, %rdx)
    movhpd  %xmm5, 8(%r10, %rdx)

    # Store new_a
    movlpd  %xmm2, (%r10, %rcx)
    movhpd  %xmm3, 8(%r10, %rcx)

    incq    %r11
    cmpq    %r13, %r11
    jl      .Lfft_j_loop

    # Next s
    addq    %r12, %r15
    cmpq    %rdi, %r15
    jl      .Lfft_s_loop

    # Next len
    shlq    $1, %r12
    cmpq    %rdi, %r12
    jle     .Lfft_len_loop

.Lfft_exit:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size fft, .-fft
