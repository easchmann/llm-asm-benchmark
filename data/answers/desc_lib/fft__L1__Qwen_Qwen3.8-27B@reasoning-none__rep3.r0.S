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
    # tw has n/2 complex numbers, each 16 bytes, so tw array size = n*8 bytes = n/2 * 16
    # We need an array of n complex numbers = n*16 bytes = 16*n bytes

    # Compute size: 16 * n bytes
    movq    %rbx, %rax
    shlq    $4, %rax        # rax = n * 16
    subq    %rax, %rsp      # allocate space (aligned since rsp is 16-aligned)
    movq    %rsp, %r15      # r15 = w array base

    # Load w from tw
    # For m = 0 to n/2 - 1: w[m] = tw[m]
    # For m = n/2 to n - 1: w[m] = -tw[m - n/2]

    # Load tw into w[0..n/2-1]
    movq    %rbx, %rax
    shrq    $1, %rax        # rax = n/2
    # rax * 16 = bytes to copy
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
    movl    $1, %edx        # count = n/2
    movq    %rax, %r11      # save n/2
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
            movlpd  (%rax), %xmm2       # xmm2 = x[j].real
            movhpd  (%rax), %xmm3       # xmm3 = x[j].imag

            # Load w[m]: real at r15 + 16*m, imag at r15 + 16*m + 8
            movq    %r8, %rax
            shlq    $4, %rax    # 16*m
            addq    %r15, %rax  # rax = &w[m]
            movlpd  (%rax), %xmm4       # xmm4 = w[m].real
            movhpd  (%rax), %xmm5       # xmm5 = w[m].imag

            # complex multiply: (a+bi)(c+di) = (ac-bd) + (ad+bc)i
            # a = xmm2 (x_real), b = xmm3 (x_imag)
            # c = xmm4 (w_real), d = xmm5 (w_imag)
            # ac - bd
            mulpd   %xmm4, %xmm2    # xmm2 = a*c
            mulpd   %xmm5, %xmm3    # xmm3 = b*d
            subpd   %xmm3, %xmm2    # xmm2 = ac - bd
            # ad + bc
            # need to reload a and b since we overwrote them
            # a is x_real, b is x_imag, c is w_real, d is w_imag
            # ad = x_real * w_imag, bc = x_imag * w_real
            # We have:
            #   xmm2 = ac - bd (real part of product)
            # For imag part: ad + bc
            # Let's redo this more carefully.
            # Reload values or use different approach.
            # Actually let's restructure:
            # a = x_re, b = x_im, c = w_re, d = w_im
            # real = a*c - b*d
            # imag = a*d + b*c

            # We already computed a*c in xmm2 (before subtract) - but we overwrote
            # Let's do it step by step with more registers
            # xmm2 was a*c, xmm3 was b*d
            # But we did subpd so xmm2 = a*c - b*d = real part
            # For imag: a*d + b*c
            # We need a*d and b*c. We lost a and b.
            # Let me redo:
            # Load x[j] into xmm2 (re), xmm3 (im)
            # Load w[m] into xmm4 (re), xmm5 (im)
            # temp1 = xmm2 * xmm4  (a*c)
            # temp2 = xmm3 * xmm5  (b*d)
            # real = temp1 - temp2
            # temp3 = xmm2 * xmm5  (a*d)
            # temp4 = xmm3 * xmm4  (b*c)
            # imag = temp3 + temp4

            # Let me redo from scratch with the loaded values
            # I'll reload
            movq    %r9, %rax
            shlq    $4, %rax
            addq    %r13, %rax
            movlpd  (%rax), %xmm2
            movhpd  (%rax), %xmm3

            movq    %r8, %rax
            shlq    $4, %rax
            addq    %r15, %rax
            movlpd  (%rax), %xmm4
            movhpd  (%rax), %xmm5

            # a*c
            movlpd  %xmm2, %xmm6
            mulpd   %xmm4, %xmm6    # xmm6 = a*c
            # b*d
            movlpd  %xmm3, %xmm7
            mulpd   %xmm5, %xmm7    # xmm7 = b*d
            # real = a*c - b*d
            subpd   %xmm7, %xmm6    # xmm6 = real
            # a*d
            movlpd  %xmm2, %xmm7
            mulpd   %xmm5, %xmm7    # xmm7 = a*d
            # b*c
            movlpd  %xmm3, %xmm2
            mulpd   %xmm4, %xmm2    # xmm2 = b*c
            # imag = a*d + b*c
            addpd   %xmm2, %xmm7    # xmm7 = imag

            # Accumulate: sum_real += real, sum_imag += imag
            addpd   %xmm6, %xmm0
            addpd   %xmm7, %xmm1

            incq    %r9
            cmpq    %rbx, %r9
            jl      .Lj_loop

        # Store y[k]
        movq    %r10, %rax
        shlq    $4, %rax    # 16*k
        addq    %r14, %rax
        movlpd  %xmm0, (%rax)
        movhpd  %xmm1, (%rax)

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
    movlpd  (%rdx), %xmm0
    movhpd  8(%rdx), %xmm1
    movlpd  %xmm0, (%rcx)
    movhpd  %xmm1, 8(%rcx)
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    leave
    ret
