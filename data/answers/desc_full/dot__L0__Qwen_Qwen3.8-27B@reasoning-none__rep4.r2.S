    .text
    .globl dot
    .type dot, @function

dot:
    # System V ABI:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # Return in xmm0

    # Use SSE2 scalar operations (scalar double)
    # Need to use movsd with explicit 64-bit memory operand size (q)

    # Initialize s = 0.0
    xorpd   xmm0, xmm0        # s = 0.0 (both lanes zero, scalar double in xmm0)

.Lloop_start:
    movsd   xmm1, (%rsi)      # xmm1 = x[i] (load 8 bytes from rsi)
    movsd   xmm2, (%rdx)      # xmm2 = y[i] (load 8 bytes from rdx)
    mulsd   xmm1, xmm2         # xmm1 = x[i] * y[i]
    addsd   xmm0, xmm1         # s += x[i] * y[i]

    addq    $8, %rsi           # x += 8 (next double)
    addq    $8, %rdx           # y += 8 (next double)
    decq    %rdi               # n--

    jnz     .Lloop_start       # if n != 0, loop

    ret

    .size dot, .-dot
