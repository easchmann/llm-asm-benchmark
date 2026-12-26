    .text
    .globl dot
    .type dot, @function
dot:
    # System V calling convention:
    # %rdi = n
    # %rsi = x
    # %rdx = y
    # Return value in %xmm0

    # Check if n == 0 (though problem says n >= 1, be safe)
    test %rdi, %rdi
    jz .Lend

    # Zero out the accumulator
    xorps %xmm0, %xmm0

    # We'll use a simple scalar loop with SSE2
    # x in %rsi, y in %rdx, count in %rcx

.Lloop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lloop

.Lend:
    ret

    .size dot, .-dot
