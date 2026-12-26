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
    subq    $32, %rsp

    # %rdi = n
    # %rsi = tw
    # %rdx = x
    # %rcx = y
    # %r8  = rsi (tw)
    # %r9  = rdx (x)
    # %r10 = rcx (y)
    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rcx, %r10

    # Compute bits: number of bits such that 2^bits = n
    # n is a power of 2, at least 1
    # bits = log2(n)
    # Use BSR: find the bit position of the most significant set bit
    # For n=1, bits=0; n=2, bits=1; n=4, bits=2; etc.
    # Since n is power of 2, bits = index of highest set bit
    # If n=1, bsr will fail (undefined for 0), but n>=1
    # Actually bsr works for n>=1. For n=1, bsr returns 0.
    # For n=2, bsr returns 1. For n=4, bsr returns 2.
    # So bits = bsr(n)

    movq    %rdi, %r11
    bsrl    %r11, %r11   # r11 = bits = log2(n)
    # r11 is now the number of stages (bits)

    # Part 1: Bit-reversal permutation
    # For each i in [0, n), compute reversed index r
    # r = reverse_bits(i, bits)
    # y[2*r] = x[2*i], y[2*r+1] = x[2*i+1]

    # We'll iterate i from 0 to n-1
    # For each i, compute r by reversing the lower 'bits' bits of i

    # Let's use a loop:
    # i = 0
    # while i < n:
    #   compute r = bit_reverse(i, bits)
    #   y[2r] = x[2i]
    #   y[2r+1] = x[2i+1]
    #   i++

    movq    $0, %rax       # i = 0
    testq   %rdi, %rdi
    je      .Lbitrev_done

.Lbitrev_loop:
    movq    %rax, %r12     # r12 = i
    # Compute bit-reversed value of i using 'bits' bits
    # r = 0
    # for b = 0 to bits-1:
    #   r |= ((i >> b) & 1) << (bits - 1 - b)
    #
    # We can do this with a loop or use a trick.
    # Let's use a simple loop.
    movq    $0, %r13       # r = 0
    movq    %r11, %r14     # r14 = bits (count for inner loop)
    testq   %r14, %r14
    je      .Lbitrev_done_i

.Lbitrev_inner:
    # b goes from 0 to bits-1
    # We need to extract bit b of i, and place it at position (bits-1-b) of r
    # Use a counter for b
    # Let's use r15 as b counter, starting at 0
    # Actually, let me restructure: use r15 as b
    movq    $0, %r15       # b = 0
.Lbitrev_inner_b:
    # Extract bit b of i (r12)
    shlq    %r15, %rax
    andq    $1, %rax
    # Place this bit at position (bits-1-b) in r (r13)
    # Position = bits - 1 - b = r11 - 1 - r15
    leaq    (%r11, -1), %rax
    subq    %r15, %rax     # rax = bits - 1 - b
    movq    %rax, %rax
    shlq    %rax, %rax
    andq    $1, %rax       # This is wrong, we need to shift the bit
    # Let me redo this more carefully
    # We have the bit value in al (0 or 1) from the previous andq $1, %rax
    # But we overwrote rax. Let me use different registers.

    # Let me restart the bit-reversal computation more carefully.

.Lbitrev_loop2:
    # Recompute: i is in r12
    movq    %r12, %rax
    movq    $0, %r13       # r = 0
    movq    %r11, %r14     # r14 = bits
    testq   %r14, %r14
    je      .Lbitrev_done_i
    movq    $0, %r15       # b = 0
.Lbitrev_inner2:
    # Get bit b of r12 (i)
    movq    %r12, %rax
    shlq    %r15, %rax
    andq    $1, %rax       # rax = bit b of i
    # Compute shift amount: bits - 1 - b
    leaq    (%r11, -1), %rbx
    subq    %r15, %rbx     # rbx = bits - 1 - b
    shlq    %rbx, %rax     # rax = bit shifted to position (bits-1-b)
    orq     %rax, %r13     # r |= this bit
    incq    %r15
    cmpq    %r14, %r15
    jl      .Lbitrev_inner2
    # r13 = r (bit-reversed index)

.Lbitrev_done_i:
    # y[2*r] = x[2*i], y[2*r+1] = x[2*i+1]
    # Load from x: r9 + 2*i*8
    # Store to y: r10 + 2*r*8
    movq    %r12, %rax
    shlq    $4, %rax       # rax = 2*i*8 = i*16 (byte offset for real+imag of complex i)
    movq    %r13, %rbx
    shlq    $4, %rbx       # rbx = 2*r*8 = r*16

    movlpd  (%r9, %rax), %xmm0     # Load real part of x[i]
    movhpd  (%r9, %rax), %xmm1     # Load imag part of x[i]

    movlpd  %xmm0, (%r10, %rbx)    # Store real part to y[r]
    movhpd  %xmm1, (%r10, %rbx)    # Store imag part to y[r]

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lbitrev_loop2

.Lbitrev_done:
    # Part 2: FFT butterfly operations
    # for len = 2; len <= n; len *= 2:
    #   half = len/2, step = n/len
    #   for s = 0; s < n; s += len:
    #     for j = 0; j < half; j++:
    #       ... butterfly ...

    # Initialize len = 2
    movq    $2, %r12       # len
    cmpq    %rdi, %r12
    jg      .Lfft_done

.Lfft_len_loop:
    # r12 = len
    movq    %r12, %rax
    shrq    $1, %rax       # rax = half = len/2
    movq    %rax, %r13     # r13 = half

    # step = n / len
    movq    %rdi, %rax
    divq    %r12           # rax = n/len = step (rdi is n, r12 is len)
    # Wait, divq divides rdx:rax by r12. Let me be careful.
    xorq    %rdx, %rdx
    movq    %rdi, %rax
    divq    %r12           # rax = n / len = step
    movq    %rax, %r14     # r14 = step

    # s = 0
    movq    $0, %rax       # rax = s
    cmpq    %rdi, %rax
    jge     .Lfft_next_len

.Lfft_s_loop:
    # s is in rax
    # j = 0
    movq    $0, %rbx       # rbx = j
    cmpq    %r13, %rbx
    jge     .Lfft_next_s

.Lfft_j_loop:
    # j is in rbx, s is in rax, half is in r13, step is in r14, tw is in r8, y is in r10
    # wr, wi = tw[2*j*step], tw[2*j*step+1]
    # Index into tw: 2*j*step elements, so byte offset = 2*j*step*8
    movq    %rbx, %rcx
    imulq   %r14, %rcx     # rcx = j * step
    shlq    $4, %rcx       # rcx = 2*j*step*8 (byte offset into tw)

    # Load wr (real) and wi (imag)
    movlpd  (%r8, %rcx), %xmm0     # xmm0 = wr
    movhpd  (%r8, %rcx), %xmm1     # xmm1 = wi

    # a = y + 2*(s + j)
    # Byte offset for a: 2*(s+j)*8 = (s+j)*16
    movq    %rax, %rcx
    addq    %rbx, %rcx     # rcx = s + j
    shlq    $4, %rcx       # rcx = (s+j)*16 (byte offset into y for a)

    # b = y + 2*(s + j + half)
    # Byte offset for b: 2*(s+j+half)*8 = (s+j+half)*16
    movq    %rcx, %r15
    movq    %r13, %rcx
    shlq    $4, %rcx       # rcx = half*16
    addq    %r15, %rcx     # rcx = (s+j+half)*16 (byte offset into y for b)

    # Load a[0], a[1] (real and imag of y[s+j])
    movlpd  (%r10, %r15), %xmm2    # xmm2 = a[0] (real)
    movhpd  (%r10, %r15), %xmm3    # xmm3 = a[1] (imag)

    # Load b[0], b[1] (real and imag of y[s+j+half])
    movlpd  (%r10, %rcx), %xmm4    # xmm4 = b[0] (real)
    movhpd  (%r10, %rcx), %xmm5    # xmm5 = b[1] (imag)

    # tr = wr * b[0] - wi * b[1]
    # ti = wr * b[1] + wi * b[0]
    #
    # tr = wr * b0 - wi * b1
    # ti = wr * b1 + wi * b0

    # Compute wr*b0
    movlpd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6       # xmm6 = wr * b0

    # Compute wi*b1
    movlpd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7       # xmm7 = wi * b1

    # tr = xmm6 - xmm7
    subsd   %xmm7, %xmm6       # xmm6 = tr

    # Compute wr*b1
    movlpd  %xmm5, %xmm7
    mulsd   %xmm0, %xmm7       # xmm7 = wr * b1

    # Compute wi*b0
    movlpd  %xmm4, %xmm0       # Wait, we need wr which is in... let me use different registers
    # Let me reload wr and wi since I may have clobbered them
    # Actually xmm0 still has wr, xmm1 still has wi? Let me check.
    # I used xmm0 for wr and xmm1 for wi. Then I loaded into xmm2-xmm7.
    # xmm0 = wr, xmm1 = wi, xmm2 = a0, xmm3 = a1, xmm4 = b0, xmm5 = b1
    # xmm6 = wr*b0, xmm7 = wi*b1 (then overwritten)

    # Let me redo this more carefully with saved values.

    # Actually, let me just reload what I need.

.Lfft_j_loop2:
    # j is in rbx, s is in rax, half is in r13, step is in r14, tw is in r8, y is in r10

    # Compute byte offset for tw index: 2*j*step*8
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    shlq    $4, %rcx

    # Compute byte offsets for a and b
    movq    %rax, %r15
    addq    %rbx, %r15         # r15 = s + j
    shlq    $4, %r15           # r15 = (s+j)*16

    movq    %r13, %rcx
    shlq    $4, %rcx           # rcx = half*16
    leaq    (%r15, %rcx), %rcx # rcx = (s+j+half)*16

    # Load wr, wi
    movlpd  (%r8, %r15), %xmm0  # Wait, this is wrong. tw offset is rcx from before? No.
    # Let me use r11 for tw offset
    movq    %rbx, %r11
    imulq   %r14, %r11
    shlq    $4, %r11            # r11 = 2*j*step*8

    movlpd  (%r8, %r11), %xmm0  # xmm0 = wr
    movhpd  (%r8, %r11), %xmm1  # xmm1 = wi

    # Load a (y[s+j])
    movlpd  (%r10, %r15), %xmm2  # xmm2 = a0
    movhpd  (%r10, %r15), %xmm3  # xmm3 = a1

    # Load b (y[s+j+half])
    movlpd  (%r10, %rcx), %xmm4  # xmm4 = b0
    movhpd  (%r10, %rcx), %xmm5  # xmm5 = b1

    # tr = wr*b0 - wi*b1
    movlpd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6         # xmm6 = wr*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7         # xmm7 = wi*b1
    subsd   %xmm7, %xmm6         # xmm6 = tr

    # ti = wr*b1 + wi*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm0, %xmm7         # xmm7 = wr*b1
    movlpd  %xmm4, %xmm0         # Hmm, I clobbered xmm0. Let me use a different approach.

    # Let me save wr and wi in memory or use different registers.
    # This is getting messy. Let me use a cleaner approach.

.Lfft_j_loop3:
    # j in rbx, s in rax, half in r13, step in r14, tw in r8, y in r10

    # tw offset
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    shlq    $4, %rcx             # rcx = byte offset for tw

    # a and b offsets
    leaq    (%rax, %rbx), %r15
    shlq    $4, %r15             # r15 = byte offset for a
    movq    %r13, %rcx
    shlq    $4, %rcx
    leaq    (%r15, %rcx), %rcx   # rcx = byte offset for b

    # Load wr, wi
    movlpd  (%r8, %rcx), %xmm0   # wr
    movhpd  (%r8, %rcx), %xmm1   # wi

    # Load a0, a1
    movlpd  (%r10, %r15), %xmm2  # a0
    movhpd  (%r10, %r15), %xmm3  # a1

    # Load b0, b1
    movlpd  (%r10, %rcx), %xmm4  # b0
    movhpd  (%r10, %rcx), %xmm5  # b1

    # tr = wr*b0 - wi*b1
    movlpd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6
    movlpd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6         # xmm6 = tr

    # ti = wr*b1 + wi*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm0, %xmm7
    movlpd  %xmm4, %xmm0         # oops, clobbered wr

    # Let me save wr and wi to stack or use other methods.
    # I'll save them on the stack.

    # Actually, let me just reload what's needed.

    # For ti: I need wr*b1 + wi*b0
    # wr is in... I clobbered it. Let me reload.

    # This is inefficient but let's just be correct.

.Lfft_j_loop4:
    # j in rbx, s in rax, half in r13, step in r14, tw in r8, y in r10

    # tw byte offset
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    shlq    $4, %rcx

    # a byte offset
    leaq    (%rax, %rbx), %r15
    shlq    $4, %r15

    # b byte offset
    movq    %r13, %rax2
    shlq    $4, %rax2
    leaq    (%r15, %rax2), %rax2

    # Load wr, wi, a0, a1, b0, b1
    movlpd  (%r8, %rcx), %xmm0   # wr
    movhpd  (%r8, %rcx), %xmm1   # wi
    movlpd  (%r10, %r15), %xmm2  # a0
    movhpd  (%r10, %r15), %xmm3  # a1
    movlpd  (%r10, %rax2), %xmm4 # b0
    movhpd  (%r10, %rax2), %xmm5 # b1

    # tr = wr*b0 - wi*b1
    movlpd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6
    movlpd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6         # xmm6 = tr

    # ti = wr*b1 + wi*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm0, %xmm7
    movlpd  %xmm4, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm7         # xmm7 = ti

    # b[0] = a[0] - tr  =>  y[s+j+half] real = xmm2 - xmm6
    # b[1] = a[1] - ti  =>  y[s+j+half] imag = xmm3 - xmm7
    # a[0] = a[0] + tr  =>  y[s+j] real = xmm2 + xmm6
    # a[1] = a[1] + ti  =>  y[s+j] imag = xmm3 + xmm7

    # New b values
    subsd   %xmm6, %xmm2         # Wait, I need a0 - tr, but xmm2 has a0
    # Hmm, I need to be careful. Let me use different variables.

    # Let me compute:
    # new_b0 = a0 - tr = xmm2 - xmm6
    # new_b1 = a1 - ti = xmm3 - xmm7
    # new_a0 = a0 + tr = xmm2 + xmm6
    # new_a1 = a1 + ti = xmm3 + xmm7

    # But I'm modifying xmm2 and xmm3 in place. Let me save them.

    # Save a0 and a1
    movlpd  %xmm2, (%rsp)        # Save a0
    movlpd  %xmm3, 8(%rsp)       # Save a1

    # Compute new values
    movlpd  %xmm2, %xmm2
    subsd   %xmm6, %xmm2         # xmm2 = new_b0
    movlpd  %xmm3, %xmm3
    subsd   %xmm7, %xmm3         # xmm3 = new_b1

    # Restore a0, a1 and compute new a
    movlpd  (%rsp), %xmm2
    movlpd  8(%rsp), %xmm3
    addsd   %xmm6, %xmm2         # xmm2 = new_a0
    addsd   %xmm7, %xmm3         # xmm3 = new_a1

    # Store new b to y[s+j+half]
    movlpd  %xmm2, (%r10, %rax2)  # Wait, xmm2 now has new_a0, not new_b0
    # I messed up. Let me redo.

    # OK let me be very explicit.

    # After computing:
    # tr in xmm6
    # ti in xmm7
    # a0 saved at (%rsp)
    # a1 saved at 8(%rsp)
    #
    # new_b0 = a0 - tr
    # new_b1 = a1 - ti
    # new_a0 = a0 + tr
    # new_a1 = a1 + ti

    # Load a0, a1 again
    movlpd  (%rsp), %xmm2         # a0
    movlpd  8(%rsp), %xmm3        # a1

    # new_b0 = a0 - tr
    movlpd  %xmm2, %xmm4
    subsd   %xmm6, %xmm4          # xmm4 = new_b0

    # new_b1 = a1 - ti
    movlpd  %xmm3, %xmm5
    subsd   %xmm7, %xmm5          # xmm5 = new_b1

    # new_a0 = a0 + tr
    addsd   %xmm6, %xmm2          # xmm2 = new_a0

    # new_a1 = a1 + ti
    addsd   %xmm7, %xmm3          # xmm3 = new_a1

    # Store new_b to y[s+j+half] at offset rax2
    movlpd  %xmm4, (%r10, %rax2)
    movhpd  %xmm5, (%r10, %rax2)

    # Store new_a to y[s+j] at offset r15
    movlpd  %xmm2, (%r10, %r15)
    movhpd  %xmm3, (%r10, %r15)

    # Next j
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lfft_j_loop4

.Lfft_next_s:
    # s += len
    addq    %r12, %rax
    cmpq    %rdi, %rax
    jl      .Lfft_s_loop

.Lfft_next_len:
    # len *= 2
    shlq    $1, %r12
    cmpq    %rdi, %r12
    jle     .Lfft_len_loop

.Lfft_done:
    # Epilogue
    addq    $32, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size fft, .-fft
