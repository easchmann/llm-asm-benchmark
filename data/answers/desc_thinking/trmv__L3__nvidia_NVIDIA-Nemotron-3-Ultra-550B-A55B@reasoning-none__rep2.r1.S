.section .text
.global trmv
.type trmv, @function

trmv:
    # System V AMD64 Calling Convention:
    # rdi = n (long)
    # rsi = L (const double*)
    # rdx = x (const double*)
    # rcx = y (double*)

    testq   %rdi, %rdi
    jle     .Ldone

    # Register assignment:
    # rdi = n (preserved)
    # rsi = L base
    # rdx = x base
    # rcx = y base
    # r8  = i (row index)
    # r9  = j (col index)
    # r10 = L_row_base (pointer to L[i* n])
    # r11 = scratch / limit check

    xorq    %r8, %r8            # i = 0

.Louter_loop:
    cmpq    %rdi, %r8
    jge     .Ldone              # if i >= n, done

    # Calculate L_row_base = L + i * n * 8
    # r10 = rsi + r8 * rdi * 8
    imulq   %rdi, %r8, %r10     # r10 = i * n
    leaq    (%rsi,%r10,8), %r10 # r10 = L + i*n*8 (byte address)

    vxorpd  %ymm0, %ymm0, %ymm0 # sum = 0 (YMM0)

    xorq    %r9, %r9            # j = 0

.Linner_loop:
    cmpq    %r8, %r9
    jg      .Linner_done        # if j > i, done with row

    # Vectorized path: process 4 doubles if j+3 <= i
    leaq    3(%r9), %r11
    cmpq    %r8, %r11
    jg      .Linner_scalar      # Not enough for full vector, go scalar

    # Vector load: 4 doubles from L (row i, cols j..j+3)
    # Address: r10 (L_row_base) + r9*8
    vmovupd (%r10,%r9,8), %ymm1
    # Vector load: 4 doubles from x (cols j..j+3)
    # Address: rdx (x_base) + r9*8
    vmovupd (%rdx,%r9,8), %ymm2

    vmulpd  %ymm2, %ymm1, %ymm1 # L * x
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate

    addq    $4, %r9             # j += 4
    jmp     .Linner_loop

.Linner_scalar:
    # Scalar path: process 1 double
    # Address L: r10 + r9*8
    vmovsd  (%r10,%r9,8), %xmm1
    # Address x: rdx + r9*8
    vmovsd  (%rdx,%r9,8), %xmm2

    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0 # Add to low 64 bits of ymm0

    addq    $1, %r9             # j += 1
    jmp     .Linner_loop

.Linner_done:
    # Horizontal sum of YMM0 (4 doubles) -> scalar
    # YMM0 = [d3, d2, d1, d0] (high to low lanes)
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = [d3, d2]
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [d1+d3, d0+d2]
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0 = [ (d0+d2)+(d1+d3), (d0+d2)+(d1+d3) ]
    vmovsd  %xmm0, (%rcx,%r8,8)    # Store y[i]

    addq    $1, %r8             # i += 1
    jmp     .Louter_loop

.Ldone:
    ret

.size trmv, .-trmv
