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

    # Save arguments to callee-saved registers
    movq    %rsi, %r8      # r8 = tw
    movq    %rdx, %r9      # r9 = x
    movq    %rcx, %r10     # r10 = y

    # Compute bits = log2(n)
    # n is a power of 2, at least 1
    # For n=1, bits=0; n=2, bits=1; n=4, bits=2; etc.
    movq    %rdi, %r11
    testq   %r11, %r11
    jle     .Lbits_zero     # shouldn't happen for valid input
    bsrl    %r11, %r11      # r11 = log2(n) = bits
    jmp     .Lbits_done
.Lbits_zero:
    movq    $0, %r11
.Lbits_done:
    # r11 = bits

    # Part 1: Bit-reversal permutation
    # For each i in [0, n):
    #   r = reverse_bits(i, bits)
    #   y[2*r] = x[2*i], y[2*r+1] = x[2*i+1]

    # Handle the case where n=1 (bits=0)
    movq    %rdi, %rax
    cmpq    $1, %rax
    je      .Lbitrev_done    # If n=1, just copy x[0] to y[0]

    # For n >= 2, do the bit reversal
    # But we need to handle n=1 specially too
    # Let's just do it for all n

    movq    $0, %r12         # r12 = i
    cmpq    %rdi, %r12
    jge     .Lbitrev_done

.Lbitrev_loop:
    # r12 = i
    # Compute r = reverse_bits(i, bits)
    # r = 0
    # for b = 0 to bits-1:
    #   r |= ((i >> b) & 1) << (bits - 1 - b)

    movq    $0, %r13         # r13 = r
    movq    %r11, %r14       # r14 = bits (loop count)
    testq   %r14, %r14
    je      .Lbitrev_inner_done  # if bits=0, r=0

    movq    $0, %r15         # r15 = b
.Lbitrev_inner:
    # Get bit b of i (r12)
    movq    %r12, %rax
    shlq    %r15, %rax
    andq    $1, %rax         # rax = bit b of i (0 or 1)

    # Compute shift amount: bits - 1 - b
    leaq    (%r11, -1), %rbx
    subq    %r15, %rbx       # rbx = bits - 1 - b

    # Shift the bit to the correct position
    testq   %rbx, %rbx
    jle     .Lbitrev_inner_next
    shlq    %rbx, %rax       # rax = bit shifted to position (bits-1-b)

.Lbitrev_inner_next:
    orq     %rax, %r13       # r |= this bit
    incq    %r15
    cmpq    %r14, %r15
    jl      .Lbitrev_inner

.Lbitrev_inner_done:
    # r13 = r (bit-reversed index)
    # y[2*r] = x[2*i], y[2*r+1] = x[2*i+1]
    # Byte offset for x: i*16
    # Byte offset for y: r*16

    movq    %r12, %rax
    shlq    $4, %rax         # rax = i*16 (byte offset into x)

    movq    %r13, %rbx
    shlq    $4, %rbx         # rbx = r*16 (byte offset into y)

    # Load complex number from x and store to y
    movlpd  (%r9, %rax), %xmm0     # xmm0 = x[2*i] (real)
    movhpd  (%r9, %rax), %xmm1     # xmm1 = x[2*i+1] (imag)

    movlpd  %xmm0, (%r10, %rbx)    # y[2*r] = x[2*i]
    movhpd  %xmm1, (%r10, %rbx)    # y[2*r+1] = x[2*i+1]

    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lbitrev_loop

.Lbitrev_done:
    # Part 2: FFT butterfly operations
    # for len = 2; len <= n; len *= 2:
    #   half = len/2, step = n/len
    #   for s = 0; s < n; s += len:
    #     for j = 0; j < half; j++:
    #       ... butterfly ...

    # Initialize len = 2
    movq    $2, %r12         # r12 = len
    cmpq    %rdi, %r12
    jg      .Lfft_done

.Lfft_len_loop:
    # r12 = len
    # half = len / 2
    movq    %r12, %rax
    shrq    $1, %rax
    movq    %rax, %r13       # r13 = half

    # step = n / len
    xorq    %rdx, %rdx
    movq    %rdi, %rax
    divq    %r12             # rax = n / len = step
    movq    %rax, %r14       # r14 = step

    # s = 0
    movq    $0, %r15         # r15 = s
    cmpq    %rdi, %r15
    jge     .Lfft_next_len

.Lfft_s_loop:
    # r15 = s
    # j = 0
    movq    $0, %rbx         # rbx = j
    cmpq    %r13, %rbx
    jge     .Lfft_next_s

.Lfft_j_loop:
    # rbx = j, r15 = s, r13 = half, r14 = step
    # r8 = tw, r10 = y

    # Compute byte offset for tw: 2*j*step*8
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rax, %rax), %rax   # rax = 2*j*step
    leaq    (%rax, %rax), %rax   # rax = 4*j*step
    leaq    (%rax, %rax), %rax   # rax = 8*j*step
    leaq    (%rax, %rax), %rax   # rax = 16*j*step = 2*j*step*8

    # Compute byte offset for a: (s+j)*16
    leaq    (%r15, %rbx), %rbx   # rbx = s + j
    leaq    (%rbx, %rbx), %rbx   # rbx = 2*(s+j)
    leaq    (%rbx, %rbx), %rbx   # rbx = 4*(s+j)
    leaq    (%rbx, %rbx), %rbx   # rbx = 8*(s+j)
    leaq    (%rbx, %rbx), %rbx   # rbx = 16*(s+j)

    # Compute byte offset for b: (s+j+half)*16
    # We need to save rbx for a's offset
    movq    %rbx, %r11       # r11 = byte offset for a

    # b offset = (s+j+half)*16 = a_offset + half*16
    movq    %r13, %rax       # rax = half
    leaq    (%rax, %rax), %rax   # 2*half
    leaq    (%rax, %rax), %rax   # 4*half
    leaq    (%rax, %rax), %rax   # 8*half
    leaq    (%rax, %rax), %rax   # 16*half
    leaq    (%r11, %rax), %rax   # rax = byte offset for b

    # Load wr, wi from tw
    movlpd  (%r8, %rax), %xmm0     # Wait, I used rax for b offset
    # Let me recompute tw offset in a different register

    # Let me redo this more carefully
    # tw offset = 16*j*step
    # a offset = 16*(s+j)
    # b offset = 16*(s+j+half)

    # Compute tw offset
    movq    %rbx, %r12      # Hmm, rbx has a offset now
    # Let me use different approach

    # I'll recompute everything cleanly
    # j is in... I overwrote rbx. Let me save j first.

    # This is getting messy. Let me restart the j loop with cleaner register usage.

    # j is lost. Let me restructure.

.Lfft_j_loop2:
    # Let me use:
    # r12 = j (loop variable)
    # r13 = half
    # r14 = step
    # r15 = s
    # r8 = tw, r9 = x, r10 = y
    # r11 = bits (not needed here)
    # rbx, rax, rcx, rdx, rsi, rdi for temp

    # But r12 is used for len. Let me use r15 for s, rbx for j
    # Actually, let me use a different register for the j loop

    # Let me use r11 for j
    movq    $0, %r11        # r11 = j
    cmpq    %r13, %r11
    jge     .Lfft_next_s

.Lfft_j_loop3:
    # r11 = j, r15 = s, r13 = half, r14 = step

    # tw byte offset = 16 * j * step
    movq    %r11, %rax
    imulq   %r14, %rax       # rax = j * step
    leaq    (%rax, %rax), %rax   # 2*j*step
    leaq    (%rax, %rax), %rax   # 4*j*step
    leaq    (%rax, %rax), %rax   # 8*j*step
    leaq    (%rax, %rax), %rax   # 16*j*step
    movq    %rax, %rbx       # rbx = tw offset

    # a byte offset = 16 * (s + j)
    leaq    (%r15, %r11), %rax   # rax = s + j
    leaq    (%rax, %rax), %rax   # 2*(s+j)
    leaq    (%rax, %rax), %rax   # 4*(s+j)
    leaq    (%rax, %rax), %rax   # 8*(s+j)
    leaq    (%rax, %rax), %rax   # 16*(s+j)
    movq    %rax, %rcx       # rcx = a offset

    # b byte offset = 16 * (s + j + half)
    leaq    (%r13, %rax), %rax   # rax = s + j + half
    leaq    (%rax, %rax), %rax   # 2*(s+j+half)
    leaq    (%rax, %rax), %rax   # 4*(s+j+half)
    leaq    (%rax, %rax), %rax   # 8*(s+j+half)
    leaq    (%rax, %rax), %rax   # 16*(s+j+half)
    movq    %rax, %rdx       # rdx = b offset

    # Load wr, wi
    movlpd  (%r8, %rbx), %xmm0     # xmm0 = wr
    movhpd  (%r8, %rbx), %xmm1     # xmm1 = wi

    # Load a0, a1
    movlpd  (%r10, %rcx), %xmm2    # xmm2 = a0
    movhpd  (%r10, %rcx), %xmm3    # xmm3 = a1

    # Load b0, b1
    movlpd  (%r10, %rdx), %xmm4    # xmm4 = b0
    movhpd  (%r10, %rdx), %xmm5    # xmm5 = b1

    # tr = wr*b0 - wi*b1
    movlpd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6           # xmm6 = wr*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7           # xmm7 = wi*b1
    subsd   %xmm7, %xmm6           # xmm6 = tr

    # ti = wr*b1 + wi*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm0, %xmm7           # xmm7 = wr*b1
    movlpd  %xmm4, %xmm6           # Hmm, need wi*b0
    # Wait, I need wi*b0. Let me use xmm6 for that
    movlpd  %xmm4, %xmm6
    mulsd   %xmm1, %xmm6           # xmm6 = wi*b0
    addsd   %xmm6, %xmm7           # xmm7 = ti

    # Now:
    # tr = xmm6? No, I overwrote it. Let me track:
    # After tr computation: xmm6 = tr
    # Then for ti:
    #   xmm7 = wr*b1 (from movlpd xmm5, xmm7; mulsd xmm0, xmm7)
    #   xmm6 = wi*b0 (from movlpd xmm4, xmm6; mulsd xmm1, xmm6)
    #   xmm7 = xmm7 + xmm6 = ti
    # So now: xmm7 = ti, but I lost tr!

    # Let me redo this more carefully.

    # Save tr
    # After:
    #   xmm6 = tr (wr*b0 - wi*b1)
    #   xmm7 = ti (wr*b1 + wi*b0)
    # But I need to compute both without overwriting.

    # Let me use stack or more xmm registers.

    # tr = wr*b0 - wi*b1
    # ti = wr*b1 + wi*b0

    # I'll compute:
    # temp1 = wr*b0
    # temp2 = wi*b1
    # temp3 = wr*b1
    # temp4 = wi*b0
    # tr = temp1 - temp2
    # ti = temp3 + temp4

    # Let me use xmm6, xmm7 for temporaries and save tr, ti in other xmm regs.

    # Actually, let me just reload what I need.

    # Compute tr:
    movlpd  %xmm4, %xmm6         # xmm6 = b0
    mulsd   %xmm0, %xmm6         # xmm6 = wr*b0
    movlpd  %xmm5, %xmm7         # xmm7 = b1
    mulsd   %xmm1, %xmm7         # xmm7 = wi*b1
    subsd   %xmm7, %xmm6         # xmm6 = tr

    # Compute ti:
    movlpd  %xmm5, %xmm7         # xmm7 = b1
    mulsd   %xmm0, %xmm7         # xmm7 = wr*b1
    movlpd  %xmm4, %xmm5         # Hmm, I need wi*b0
    # Let me use xmm5 for wi*b0
    movlpd  %xmm4, %xmm5         # xmm5 = b0 (I overwrote b1, but I still have b1 in xmm7 before mulsd)
    # Wait, I just did movlpd %xmm5, %xmm7 which put b1 in xmm7
    # Then mulsd %xmm0, %xmm7 gives wr*b1 in xmm7
    # Now I need wi*b0. b0 was in xmm4, which is still intact.
    mulsd   %xmm1, %xmm5         # Wait, xmm5 now has b0, but I need to multiply by wi (xmm1)
    # But I already used xmm5. Let me just load b0 again.
    # Actually, b0 is still in xmm4.
    # Let me use:
    # xmm7 currently has wr*b1
    # I need wi*b0. Load b0 from xmm4, multiply by wi (xmm1)
    # But I need a register for the result.
    # Let me use xmm6, but xmm6 has tr.
    # I'll save tr to memory.

    # This is getting too complicated. Let me just use a cleaner approach.

    # I'll compute:
    # tr = wr*b0 - wi*b1
    # ti = wr*b1 + wi*b0
    # and store tr, ti in dedicated registers.

    # Let me use:
    # xmm6 = tr
    # xmm7 = ti
    # And compute carefully.

    # tr = wr*b0 - wi*b1
    # First: wr*b0
    movlpd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6

    # Now: wi*b1
    movlpd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7

    # tr = xmm6 - xmm7
    subsd   %xmm7, %xmm6         # xmm6 = tr

    # Now for ti = wr*b1 + wi*b0
    # First: wr*b1
    movlpd  %xmm5, %xmm7
    mulsd   %xmm0, %xmm7         # xmm7 = wr*b1

    # Now: wi*b0
    movlpd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5         # xmm5 = wi*b0

    # ti = xmm7 + xmm5
    addsd   %xmm5, %xmm7         # xmm7 = ti

    # Now:
    # xmm6 = tr
    # xmm7 = ti
    # xmm2 = a0, xmm3 = a1 (still intact)

    # new_b0 = a0 - tr = xmm2 - xmm6
    # new_b1 = a1 - ti = xmm3 - xmm7
    # new_a0 = a0 + tr = xmm2 + xmm6
    # new_a1 = a1 + ti = xmm3 + xmm7

    # Compute new_b0 and new_b1
    movlpd  %xmm2, %xmm4         # xmm4 = a0
    subsd   %xmm6, %xmm4         # xmm4 = new_b0

    movlpd  %xmm3, %xmm5         # xmm5 = a1
    subsd   %xmm7, %xmm5         # xmm5 = new_b1

    # Compute new_a0 and new_a1
    addsd   %xmm6, %xmm2         # xmm2 = new_a0
    addsd   %xmm7, %xmm3         # xmm3 = new_a1

    # Store new_b to y[s+j+half]
    movlpd  %xmm4, (%r10, %rdx)
    movhpd  %xmm5, (%r10, %rdx)

    # Store new_a to y[s+j]
    movlpd  %xmm2, (%r10, %rcx)
    movhpd  %xmm3, (%r10, %rcx)

    # Next j
    incq    %r11
    cmpq    %r13, %r11
    jl      .Lfft_j_loop3

.Lfft_next_s:
    # s += len
    addq    %r12, %r15
    cmpq    %rdi, %r15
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
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size fft, .-fft
