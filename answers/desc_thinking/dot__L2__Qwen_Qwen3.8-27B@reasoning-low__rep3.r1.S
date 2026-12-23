.globl dot
.type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns: xmm0 = dot product

    mov %rsi, %r12          # x pointer
    mov %rdx, %r13          # y pointer
    mov %rdi, %r15          # n (for tail)

    # r14 = n / 4 (main loop iterations)
    mov %rdi, %r14
    shr $2, %r14

    # r15 = n % 4 (tail elements)
    and $3, %r15

    # Zero main accumulator
    vpxor %ymm0, %ymm0, %ymm0

.Lmain:
    test %r14, %r14
    jz .Lmain_done
    dec %r14
    vmovupd (%r13), %ymm1
    vmulpd (%r12), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r12
    addq $32, %r13
    jmp .Lmain

.Lmain_done:
    # Reduce ymm0 = [a, b, c, d] to [a+c, b+d] in xmm0
    vextractf128 $0, %ymm0, %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Tail: process up to 3 remaining scalar elements
    test %r15, %r15
    jz .Lfinalize

    # Element 1
    movsd (%r13), %xmm1
    mulsd (%r12), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r12
    addq $8, %r13
    decq %r15

    test %r15, %r15
    jz .Lfinalize

    # Element 2
    movsd (%r13), %xmm1
    mulsd (%r12), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r12
    addq $8, %r13
    decq %r15

    test %r15, %r15
    jz .Lfinalize

    # Element 3
    movsd (%r13), %xmm1
    mulsd (%r12), %xmm1
    addsd %xmm1, %xmm0

.Lfinalize:
    # xmm0 = [s0, s1], final answer = s0 + s1
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size dot, .-dot
