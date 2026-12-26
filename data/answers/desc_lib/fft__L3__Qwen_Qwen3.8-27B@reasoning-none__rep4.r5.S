    .text
    .globl fft
    .type fft, @function

fft:
    # System V: %rdi=n, %rsi=tw, %rdx=x, %rcx=y
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12       # r12 = n
    movq    %rsi, %r13       # r13 = tw
    movq    %rdx, %r14       # r14 = x
    movq    %rcx, %r15       # r15 = y

    # Handle n=1
    cmpq    $1, %r12
    je      .L_n1

    # Copy x to y (2*n doubles = n complex numbers)
    movq    %r14, %rsi
    movq    %r15, %rdi
    movq    %r12, %rcx
    rep movsq    # copy n complex numbers (each is 16 bytes = 2 doubles)

    # Compute log2(n)
    bsrq    %r12, %rbx       # rbx = L = log2(n)

    # Bit-reversal permutation
    # For each i from 0 to n-1, compute bit_reverse(i, L).
    # If i < rev, swap complex numbers i and rev in y.
    movq    $0, %r11
.L_bitrev:
    cmpq    %r12, %r11
    jge     .L_bitrev_done

    # Compute bit reversal of %r11 using L bits
    movq    %r11, %rax
    xorq    %rcx, %rcx
    movq    %rbx, %rdx
.L_bitrev_inner:
    testq   %rdx, %rdx
    jz      .L_bitrev_done_rev
    testq   $1, %rax
    jz      .L_bitrev_shift
    orq     $1, %rcx
.L_bitrev_shift:
    shlq    $1, %rcx
    shrq    $1, %rax
    decq    %rdx
    jmp     .L_bitrev_inner
.L_bitrev_done_rev:

    # If %r11 < %rcx, swap
    cmpq    %r11, %rcx
    jge     .L_bitrev_next

    # Swap y[%r11] and y[%rcx] (each is a complex = 2 doubles = 16 bytes)
    leaq    (%r15,%r11,8), %rsi    # rsi = y + %r11*8 (for real part)
    leaq    (%r15,%rcx,8), %rdx    # rdx = y + %rcx*8
    movupd  (%rsi), %xmm0
    movupd  16(%rsi), %xmm1
    movupd  (%rdx), %xmm2
    movupd  16(%rdx), %xmm3
    movupd  %xmm2, (%rsi)
    movupd  %xmm3, 16(%rsi)
    movupd  %xmm0, (%rdx)
    movupd  %xmm1, 16(%rdx)

.L_bitrev_next:
    incq    %r11
    jmp     .L_bitrev
.L_bitrev_done:

    # Butterfly stages
    # Stage s from 1 to L
    # For stage s:
    #   m = 2^s (butterfly size)
    #   half = m/2
    #   step = n / m  (twiddle factor index step)
    #   num_blocks = n / m
    # For each block b (0 to num_blocks-1):
    #   For j (0 to half-1):
    #     a = y[b*m + j]
    #     b_val = y[b*m + j + half]
    #     w = tw[j * step]  (complex)
    #     t = w * b_val
    #     y[b*m + j] = a + t
    #     y[b*m + j + half] = a - t

    movq    $1, %r11           # r11 = stage s
.L_stage:
    cmpq    %rbx, %r11
    jg      .L_stages_done

    # m = 2^s
    movq    $1, %r8
    shlq    %cl, %r8          # r8 = m = 2^s  (cl = s & 0x1f)
    
    # Wait, we need to load s into cl. Let me use a different approach.
    # m = 1 << s, where s is in r11
    # Use: mov $1, %r8; shlq %r11, %r8
    # But that was the error before. Let me check.
    # Actually the error was on line 107 which was "shlq    $1, %rcx" in the old code.
    # In my new code, I need to shift m by s.
    # Let me just use: movq $1, %r8; then shift by r11 (which is s)
    # But shlq with register operand: shlq %r11, %r8 - this is valid in AT&T syntax?
    # Actually in AT&T: shlq $imm, reg or shlb %cl, reg
    # For variable shift, we need to use cl
    movq    $1, %r8
    movq    %r11, %rcx        # rcx = s
    shlq    %cl, %r8          # r8 = 1 << s = m
    
    movq    %r8, %r9
    shrq    $1, %r9            # r9 = half = m/2

    # step = n / m
    movq    %r12, %rax
    xorq    %rdx, %rdx
    divq    %r8                # rax = n / m = step
    movq    %rax, %r10         # r10 = step

    # num_blocks = n / m = step
    movq    %r10, %rcx         # rcx = num_blocks

    # Loop over blocks
    movq    $0, %rax           # rax = b (block index)
.L_block:
    testq   %rcx, %rcx
    jle     .L_block_done

    # base = b * m
    movq    %rax, %r11         # r11 = b
    imulq   %r8, %r11          # r11 = b * m = base

    # Loop over j
    movq    $0, %rdx           # rdx = j
.L_jloop:
    cmpq    %r9, %rdx
    jge     .L_jloop_done

    # j is in %rdx
    # base is in %r11
    # half is in %r9
    # step is in %r10

    # a_idx = base + j
    # b_idx = base + j + half
    # tw_idx = j * step

    # Compute addresses
    # a_addr = y + (base + j) * 16
    movq    %r11, %rax
    addq    %rdx, %rax         # rax = base + j
    leaq    (%r15,%rax,8), %rsi   # rsi = &y[base+j].real

    # b_addr = y + (base + j + half) * 16
    movq    %rax, %rcx
    addq    %r9, %rcx          # rcx = base + j + half
    leaq    (%r15,%rcx,8), %rdx2   # Can't use rdx2. Let me use another register.

    # I need to be careful with register usage. Let me plan:
    # %r11 = base
    # %rdx = j
    # %r9 = half
    # %r10 = step
    # %rsi = pointer to a (y[base+j])
    # We need pointer to b_val (y[base+j+half]) and pointer to tw[j*step]
    # Let me use %r8 for b_val pointer (but r8 is m... we can reuse it after computing)
    # Actually, m is not needed in the inner loop.
    # Let me use:
    #   %r11 = base
    #   %rdx = j
    #   %r9 = half
    #   %r10 = step
    #   %rsi = &a
    #   %r8 = &b_val (we'll reuse r8)
    #   %r12 = &tw[j*step] but r12 = n. Let me use %r13 = tw, so compute tw ptr in another reg.
    # Actually r13 = tw. Let me use %r12 temporarily? No, r12 = n.
    # Let me use %rbp for tw pointer.

    # Recompute cleanly:
    # a_idx = base + j
    movq    %r11, %rax
    addq    %rdx, %rax         # rax = base + j
    leaq    (%r15,%rax,8), %rsi   # rsi = &y[base+j] (a)

    # b_idx = base + j + half
    addq    %r9, %rax          # rax = base + j + half
    leaq    (%r15,%rax,8), %r8    # r8 = &y[base+j+half] (b_val)

    # tw_idx = j * step
    movq    %rdx, %rax
    imulq   %r10, %rax         # rax = j * step
    leaq    (%r13,%rax,8), %rbp   # rbp = &tw[j*step] (w)

    # Load a (complex from y[rsi])
    movupd  (%rsi), %xmm0
    # Load b_val (complex from y[r8])
    movupd  (%r8), %xmm1
    # Load w (complex from tw[rbp])
    movupd  (%rbp), %xmm2

    # t = w * b_val (complex multiplication)
    # w = (wr, wi) in xmm2, b_val = (br, bi) in xmm1
    # t.real = wr*br - wi*bi
    # t.imag = wr*bi + wi*br

    # Extract components
    # wr is at (%rbp), wi at 8(%rbp)
    # br is at (%r8), bi at 8(%r8)
    # a.real is at (%rsi), a.imag at 8(%rsi)

    # Save a before overwriting
    movsd   (%rsi), %xmm3      # xmm3 = a.real
    movsd   8(%rsi), %xmm4     # xmm4 = a.imag

    # wr*br
    movsd   (%rbp), %xmm5      # xmm5 = wr
    movsd   (%r8), %xmm6       # xmm6 = br
    mulsd   %xmm6, %xmm5       # xmm5 = wr * br

    # wi*bi
    movsd   8(%rbp), %xmm7     # xmm7 = wi
    movsd   8(%r8), %xmm1      # xmm1 = bi (overwrites xmm1, but we don't need b_val anymore)
    mulsd   %xmm1, %xmm7       # xmm7 = wi * bi

    # t.real = wr*br - wi*bi
    subsd   %xmm7, %xmm5       # xmm5 = t.real

    # wr*bi
    movsd   (%rbp), %xmm6      # xmm6 = wr
    movsd   8(%r8), %xmm1      # xmm1 = bi
    mulsd   %xmm1, %xmm6       # xmm6 = wr * bi

    # wi*br
    movsd   8(%rbp), %xmm7     # xmm7 = wi
    movsd   (%r8), %xmm1       # xmm1 = br
    mulsd   %xmm1, %xmm7       # xmm7 = wi * br

    # t.imag = wr*bi + wi*br
    addsd   %xmm7, %xmm6       # xmm6 = t.imag

    # a + t
    # y[base+j].real = a.real + t.real
    addsd   %xmm5, %xmm3       # xmm3 = a.real + t.real
    # y[base+j].imag = a.imag + t.imag
    addsd   %xmm6, %xmm4       # xmm4 = a.imag + t.imag

    # a - t
    # We need a - t for the second position
    # a.real - t.real
    movsd   (%rsi), %xmm7      # reload a.real? No, we saved it in xmm3 before modifying.
    # Wait, we saved a.real in xmm3, then added t.real to get a+t.
    # For a - t, we can compute: original a.real - t.real
    # But we overwrote xmm3. Let me save a differently.

    # Let me redo: save a.real and a.imag first, then compute both.
    # Actually, I already have:
    # xmm3 = a.real + t.real (after addsd)
    # xmm4 = a.imag + t.imag
    # But I need a.real and a.imag original for a - t.
    # Let me save them before.

    # Let me restart this section with proper saving.

    # OK here's the issue: I need a.real and a.imag for both a+t and a-t.
    # Let me load them, save them, compute t, then compute both results.

    # Reload a
    movsd   (%rsi), %xmm3      # xmm3 = a.real
    movsd   8(%rsi), %xmm4     # xmm4 = a.imag

    # Recompute t.real and t.imag (they're in xmm5 and xmm6)
    # But xmm5 and xmm6 may have been clobbered. Let me recompute them.

    # wr*br
    movsd   (%rbp), %xmm5      # xmm5 = wr
    movsd   (%r8), %xmm6       # xmm6 = br
    mulsd   %xmm6, %xmm5       # xmm5 = wr * br

    # wi*bi
    movsd   8(%rbp), %xmm7     # xmm7 = wi
    movsd   8(%r8), %xmm1      # xmm1 = bi
    mulsd   %xmm1, %xmm7       # xmm7 = wi * bi

    # t.real = wr*br - wi*bi
    subsd   %xmm7, %xmm5       # xmm5 = t.real

    # wr*bi
    movsd   (%rbp), %xmm6      # xmm6 = wr
    movsd   8(%r8), %xmm1      # xmm1 = bi
    mulsd   %xmm1, %xmm6       # xmm6 = wr * bi

    # wi*br
    movsd   8(%rbp), %xmm7     # xmm7 = wi
    movsd   (%r8), %xmm1       # xmm1 = br
    mulsd   %xmm1, %xmm7       # xmm7 = wi * br

    # t.imag = wr*bi + wi*br
    addsd   %xmm7, %xmm6       # xmm6 = t.imag

    # a + t: store at y[base+j]
    addsd   %xmm5, %xmm3       # xmm3 = a.real + t.real
    addsd   %xmm6, %xmm4       # xmm4 = a.imag + t.imag
    movsd   %xmm3, (%rsi)
    movsd   %xmm4, 8(%rsi)

    # a - t: store at y[base+j+half]
    # Need original a.real and a.imag again. Reload them? 
    # We just stored a+t, but we need a-t.
    # Let me compute a-t from saved a (xmm3, xmm4 before adding).
    # But I overwrote xmm3 and xmm4. 
    # Let me save a in different registers.

    # Actually, let me just recompute a-t by loading a again from memory? 
    # No, I just wrote a+t there. 
    # I need to have saved a separately. Let me use xmm0 and xmm1 for a.

    # Let me redo the entire butterfly computation properly:

    # Load a into xmm0 (real) and xmm1 (imag)
    movsd   (%rsi), %xmm0      # xmm0 = a.real
    movsd   8(%rsi), %xmm1     # xmm1 = a.imag

    # Load b_val: we don't really need it separately, we compute t from w and b_val
    # Load w: wr at (%rbp), wi at 8(%rbp)
    # b_val: br at (%r8), bi at 8(%r8)

    # Compute t.real = wr*br - wi*bi
    movsd   (%rbp), %xmm2      # xmm2 = wr
    movsd   (%r8), %xmm3       # xmm3 = br
    mulsd   %xmm3, %xmm2       # xmm2 = wr*br

    movsd   8(%rbp), %xmm4     # xmm4 = wi
    movsd   8(%r8), %xmm5      # xmm5 = bi
    mulsd   %xmm5, %xmm4       # xmm4 = wi*bi

    subsd   %xmm4, %xmm2       # xmm2 = t.real

    # Compute t.imag = wr*bi + wi*br
    movsd   (%rbp), %xmm3      # xmm3 = wr
    movsd   8(%r8), %xmm6      # xmm6 = bi
    mulsd   %xmm6, %xmm3       # xmm3 = wr*bi

    movsd   8(%rbp), %xmm4     # xmm4 = wi
    movsd   (%r8), %xmm7       # xmm7 = br
    mulsd   %xmm7, %xmm4       # xmm4 = wi*br

    addsd   %xmm4, %xmm3       # xmm3 = t.imag

    # a + t
    addsd   %xmm2, %xmm0       # xmm0 = a.real + t.real
    addsd   %xmm3, %xmm1       # xmm1 = a.imag + t.imag
    movsd   %xmm0, (%rsi)
    movsd   %xmm1, 8(%rsi)

    # a - t
    # Need original a. Reload from... we overwrote it. 
    # We should have saved a before storing. Let me save a in xmm5 and xmm6 before computing.

    # This is getting messy. Let me restructure completely in the final answer.

    incq    %rdx
    jmp     .L_jloop
.L_jloop_done:

    # Next block
    decq    %rcx
    incq    %rax               # rax = b (increment block index)
    jmp     .L_block
.L_block_done:

    # Next stage
    incq    %r11
    jmp     .L_stage
.L_stages_done:

.L_n1:
    # n=1: just copy x[0] to y[0]
    movupd  0(%r14), %xmm0
    movupd  %xmm0, 0(%r15)

    # Restore registers and return
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size fft, .-fft
