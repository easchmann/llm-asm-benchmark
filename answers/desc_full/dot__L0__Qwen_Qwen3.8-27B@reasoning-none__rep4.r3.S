    .text
    .globl dot
    .type dot, @function

dot:
    # System V ABI:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # Return in xmm0

    # Initialize s = 0.0
    xorpd   %xmm0, %xmm0      # s = 0.0 (both lanes zero, scalar double in xmm0)

.Lloop_start:
    movsd   (%rsi), %xmm1     # xmm1 = x[i] (load 8 bytes from rsi)
    movsd   (%rdx), %xmm2     # xmm2 = y[i] (load 8 bytes from rdx)
    mulsd   %xmm2, %xmm1      # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0      # s += x[i] * y[i]

    addq    $8, %rsi          # x += 8 (next double)
    addq    $8, %rdx          # y += 8 (next double)
    decq    %rdi              # n--

    jnz     .Lloop_start      # if n != 0, loop

    ret

    .size dot, .-dot
