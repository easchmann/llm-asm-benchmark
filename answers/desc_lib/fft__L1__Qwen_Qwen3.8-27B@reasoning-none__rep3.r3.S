# fft: void fft(long n, const double *tw, const double *x, double *y)
# Complex DFT: y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# where w is derived from tw with sign flip for second half

    .globl fft
    .text

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Arguments:
    # %rdi = n
    # %rsi = tw
    # %rdx = x
    # %rcx = y

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = tw base
    movq    %rdx, %r13      # r13 = x base
    movq    %rcx, %r14      # r14 = y base

    # Check if n == 1: special case
    cmpq    $1, %rbx
    je      .Ln1

    # Build w array on stack: w[m] for m=0..n-1
    # w[m] = tw[m] for m < n/2, -tw[m - n/2] for m >= n/2
    # tw has n/2 complex numbers, each 16 bytes, so tw array size = n*8 bytes
    # We need an array of n complex numbers = n*16 bytes

    # Compute size: 16 * n bytes
    movq    %rbx, %rax
    shlq    $4, %rax        # rax = n * 16
    subq    %rax, %rsp      # allocate space
    movq    %rsp, %r15      # r15 = w array base

    # Load tw into w[0..n/2-1]
    movq    %rbx, %rax
    shrq    $1, %rax        # rax = n/2
    movq    %rax, %rcx
    shlq    $4, %rcx        # rcx = n/2 * 16 = n*8 bytes to copy
    movq    %r12, %rsi      # src = tw
    movq    %r15, %rdi      # dst = w
    rep movsb

    # Now fill w[n/2 .. n-1] = -tw[0 .. n/2-1]
    # r15 = w base
    # w + n/2*16 = w + n*8
    movq    %rbx, %rax
    shll    $3, %eax        # eax = n*8 (byte offset to second half of w)
    addq    %r15, %rax      # rax = &w[n/2]
    movq    %rax, %rdi      # dst
    movq    %r12, %rsi      # src = tw
    movq    %rbx, %rax
    shrq    $1, %rax        # rax = n/2
    movq    %rax, %r11      # r11 = n/2

    .Lsign_loop:
        testq   $0, %r11
        jz      .Lsign_done
        # Load tw complex
        movupd  (%rsi), %xmm0
        # Negate
        xorps   %xmm1, %xmm1
        xorps   %xmm1, %xmm0
        # Store to w
        movupd  %xmm0, (%rdi)
        addq    $16, %rsi
        addq    $16, %rdi
        decq    %r11
    .Lsign_done:

    # Now compute y[k] = sum_{j=0}^{n-1} x[j] * w[(j*k) mod n] for k=0..n-1
    # x[j] is at r13 + 16*j, w[m] is at r15 + 16*m
    # y[k] is at r14 + 16*k

    # We'll iterate k from 0 to n-1
    # For each k, accumulate sum = 0
    # For j = 0 to n-1:
    #   m = (j * k) mod n
    #   term = x[j] * w[m]
    #   sum += term

    # Use xmm registers for accumulator:
    #   %xmm0 = sum_real, %xmm1 = sum_imag

    movq    $0, %r10        # r10 = k
    .Lk_loop:
        # Initialize sum to 0
        xorps   %xmm0, %xmm0
        xorps   %xmm1, %xmm1

        # j = 0 to n-1
        movq    $0, %r9         # r9 = j
        .Lj_loop:
            # m = (j * k) mod n
            movq    %r9, %rax
            mulq    %r10        # rax = j * k
            movq    %rbx, %rcx
            divq    %rcx        # rax = (j*k)/n, rdx = (j*k) mod n
            movq    %rdx, %r8   # r8 = m = (j*k) mod n

            # Load x[j]: real at r13 + 16*j, imag at r13 + 16*j + 8
            movq    %r9, %rax
            shlq    $4, %rax    # 16*j
            addq    %r13, %rax  # rax = &x[j]
            movupd  (%rax), %xmm2       # xmm2 = x[j].real (low), x[j].imag (high)

            # Load w[m]: real at r15 + 16*m, imag at r15 + 16*m + 8
            movq    %r8, %rax
            shlq    $4, %rax    # 16*m
            addq    %r15, %rax  # rax = &w[m]
            movupd  (%rax), %xmm4       # xmm4 = w[m].real (low), w[m].imag (high)

            # Complex multiply: (a+bi)(c+di) = (ac-bd) + (ad+bc)i
            # a = x[j].real (xmm2 low), b = x[j].imag (xmm2 high)
            # c = w[m].real (xmm4 low), d = w[m].imag (xmm4 high)

            # Compute ac: multiply low halves
            movlpd  0(%rsp), %xmm5    # This won't work, let me use a different approach

            # Actually, let's use a cleaner approach with temporary storage on stack
            # But we need to be careful. Let's use movhpd/movlpd to extract halves.
            # The issue is that movlpd/movhpd in AT&T syntax has specific operand requirements.
            # Let me use a different strategy: unpack and work with individual doubles.

            # Let's store the values to stack temporarily
            # Stack layout for temporaries (we have plenty of stack space)
            # But we already have the w array allocated, so let's use higher addresses
            
            # Actually, the issue with movlpd is that in AT&T syntax,
            # movlpd xmm, m64 means "move low double from memory to xmm"
            # and movlpd m64, xmm means "move low double from xmm to memory"
            # We want to extract halves, so we should use:
            #   movhpd xmm2, xmm5  -> puts high half of xmm2 into low half of xmm5? No...
            
            # Let me reconsider. In AT&T syntax:
            # movlpd src, dst where src is m64 and dst is xmm: loads low 64 bits of src into low 64 bits of dst
            # movhpd src, dst where src is m64 and dst is xmm: loads high 64 bits of src into high 64 bits of dst
            
            # To extract the low double from xmm2 into xmm5:
            # We can use: movq %xmm2, %xmm5  but that copies both.
            
            # Better approach: use shufpd to rearrange, or use separate registers.
            # Let me just do the complex multiplication step by step with unpacking.

            # Extract a (real of x[j]) and b (imag of x[j])
            # Extract c (real of w[m]) and d (imag of w[m])

            # Use the fact that we can multiply and then extract results.
            # Alternative: compute all products and then combine.

            # Let's use a stack-based temporary area. We have plenty of space.
            # But actually, let me just do it with a different register strategy.

            # Compute: 
            # real_part = a*c - b*d
            # imag_part = a*d + b*c

            # Method:
            # 1. Compute a*c and b*d, then subtract
            # 2. Compute a*d and b*c, then add

            # Use the following approach with SSE:
            # Load a and b into separate xmm registers using movd (move 32-bit) won't work for doubles.
            # Use movq from stack.

            # Let's allocate 64 bytes of temp space on stack
            # We'll use offsets from %rsp
            # But we need to be careful not to clobber our w array.
            # Since rsp points to the start of w, we can use offsets below rsp (negative) 
            # or we can save/restore. Actually, let's just use the stack more carefully.

            # Alternative clean approach:
            # Store x[j] and w[m] to stack, then extract components.

            # Let me use a simpler approach: just compute using individual double operations.
            # We can use:
            #   movhpd %xmm2, %xmm3  # In AT&T: this is "movhpd xmm2, xmm3" which moves
            #                         # the high 64 bits of xmm2 into the low 64 bits of xmm3? 
            #                         # No, movhpd is specifically for memory operands in some forms.
            
            # The correct SSE2 instruction to move between xmm halves is not directly available.
            # We need to use unpack or shuffle.
            
            # Let's use shufpd:
            # shufpd src, dst: shuffles packed double values from src and dst
            # shufpd $0, %xmm2, %xmm5 -> xmm5 = (xmm2_low, xmm2_low)
            # shufpd $1, %xmm2, %xmm5 -> xmm5 = (xmm2_high, xmm2_high)
            
            # That's what we need!

            # a = x[j].real = low of xmm2
            # b = x[j].imag = high of xmm2
            # c = w[m].real = low of xmm4
            # d = w[m].imag = high of xmm4

            # Get a: shufpd to get low half duplicated
            # shufpd $0, %xmm2, %xmm5  -> xmm5 = (a, a)
            # shufpd $1, %xmm2, %xmm6  -> xmm6 = (b, b)
            # shufpd $0, %xmm4, %xmm7  -> xmm7 = (c, c)
            # shufpd $1, %xmm4, %xmm8  -> xmm8 = (d, d)

            # Now:
            # ac = a*c: mulpd %xmm7, %xmm5 -> (a*c, a*c)
            # bd = b*d: mulpd %xmm8, %xmm6 -> (b*d, b*d)
            # real = ac - bd: subpd %xmm6, ... wait, need to be careful

            # Let me redo this more carefully:
            # xmm5 = (a, a)
            # xmm6 = (b, b)  
            # xmm7 = (c, c)
            # xmm8 = (d, d)

            # ac = mulpd %xmm7, %xmm5  -> (a*c, a*c)
            # bd = mulpd %xmm8, %xmm6  -> (b*d, b*d)
            # real = ac - bd: subpd %xmm6, %xmm5 won't work directly because we overwrote

            # Let me use more registers:
            # %xmm5 = (a, a)
            # %xmm6 = (b, b)
            # %xmm7 = (c, c)
            # %xmm8 = (d, d)

            # %xmm9 = a*c = mulpd %xmm7, %xmm5
            # %xmm10 = b*d = mulpd %xmm8, %xmm6
            # %xmm11 = a*d = mulpd %xmm8, %xmm5
            # %xmm12 = b*c = mulpd %xmm7, %xmm6

            # real = xmm9 - xmm10
            # imag = xmm11 + xmm12

            shufpd  $0, %xmm2, %xmm5    # xmm5 = (a, a)
            shufpd  $1, %xmm2, %xmm6    # xmm6 = (b, b)
            shufpd  $0, %xmm4, %xmm7    # xmm7 = (c, c)
            shufpd  $1, %xmm4, %xmm8    # xmm8 = (d, d)

            mulpd   %xmm7, %xmm9        # xmm9 = (a*c, a*c)
            mulpd   %xmm8, %xmm10       # xmm10 = (b*d, b*d)
            mulpd   %xmm8, %xmm11       # xmm11 = (a*d, a*d)
            mulpd   %xmm7, %xmm12       # xmm12 = (b*c, b*c)

            subpd   %xmm10, %xmm9       # xmm9 = (a*c - b*d, a*c - b*d) = (real, real)
            addpd   %xmm12, %xmm11      # xmm11 = (a*d + b*c, a*d + b*c) = (imag, imag)

            # Accumulate: sum_real += real, sum_imag += imag
            # %xmm0 = sum_real, %xmm1 = sum_imag
            addpd   %xmm9, %xmm0
            addpd   %xmm11, %xmm1

            incq    %r9
            cmpq    %rbx, %r9
            jl      .Lj_loop

        # Store y[k]
        movq    %r10, %rax
        shlq    $4, %rax    # 16*k
        addq    %r14, %rax
        # xmm0 = (sum_real, sum_real), store low 64 bits
        # xmm1 = (sum_imag, sum_imag), store low 64 bits
        movq    %xmm0, (%rax)
        movq    %xmm1, 8(%rax)

        incq    %r10
        cmpq    %rbx, %r10
        jl      .Lk_loop

    # Restore stack for w array
    movq    %rbx, %rax
    shlq    $4, %rax
    addq    %rax, %rsp

    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    leave
    ret

.Ln1:
    # n = 1: y[0] = x[0] * w(0) = x[0] * 1 = x[0]
    # Just copy x[0] to y[0]
    movq    (%rdx), %rax
    movq    8(%rdx), %rcx
    movq    %rax, (%r14)
    movq    %rcx, 8(%r14)
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    leave
    ret
