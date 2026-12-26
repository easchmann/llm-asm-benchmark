    .text
    .globl dot
    .type dot, @function

dot:
    # System V ABI:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # Return in xmm0

    # n is at least 1, so we don't need to handle n == 0 specially.
    # We'll use a loop that processes elements one at a time for simplicity,
    # or we could do some unrolling/SIMD. Let's do a simple scalar loop first
    # since the problem doesn't require high optimization, but we could use SIMD.
    # Let's do a basic scalar loop for correctness.

    mov     rax, rdi          # rax = i = 0 (loop counter)
    xorps   xmm0, xmm0        # s = 0.0

.Lloop:
    movq    r8, rax
    sal     r8, 3             # r8 = i * 8 (byte offset)
    movsd   xmm1, 0(rsi, r8)  # xmm1 = x[i]
    movsd   xmm2, 0(rdx, r8)  # xmm2 = y[i]
    mulsd   xmm1, xmm2        # xmm1 = x[i] * y[i]
    addsd   xmm0, xmm1        # s += x[i] * y[i]
    inc     rax               # i++
    cmp     rax, rdi          # compare i with n
    jl      .Lloop            # if i < n, loop

    ret

    .size dot, .-dot
