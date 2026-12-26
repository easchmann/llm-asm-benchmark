    .text
    .globl dot
    .type dot, @function

dot:
    # System V ABI:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # Return in xmm0

    # We'll use SSE2 for a simple scalar loop processing one double at a time.
    # This is correct and handles n >= 1.

    xorps   xmm0, xmm0        # s = 0.0 (xmm0 = 0.0)

.Lloop_start:
    movsd   xmm1, 0(%rsi)     # xmm1 = x[i]
    movsd   xmm2, 0(%rdx)     # xmm2 = y[i]
    mulsd   xmm1, xmm2         # xmm1 = x[i] * y[i]
    addsd   xmm0, xmm1         # s += x[i] * y[i]

    addq    $8, %rsi           # x += 8 (next double)
    addq    $8, %rdx           # y += 8 (next double)
    decq    %rdi               # n--

    jnz     .Lloop_start       # if n != 0, loop

    ret

    .size dot, .-dot
