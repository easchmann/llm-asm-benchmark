    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y, result in xmm0
dot:
    # zero vector accumulators and scalar accumulator
    vxorpd      ymm2, ymm2, ymm2        # accumulator A (4 doubles)
    vxorpd      ymm3, ymm3, ymm3        # accumulator B (4 doubles)
    vxorpd      xmm4, xmm4, xmm4        # scalar accumulator for remainder

    mov         r8,  rsi                # r8 = x pointer (running)
    mov         r9,  rdx                # r9 = y pointer (running)

    mov         rax, rdi                # rax = n
    shr         rax, 2                  # rax = number of 4-element blocks
    and         edi, 3                  # rdi = n mod 4 (scalar remainder count)

    # advance r8/r9 past the vector part (rax blocks * 32 bytes)
    shl         rax, 5
    add         r8,  rax
    add         r9,  rax
    shr         rax, 5                  # restore block count

    test        rax, rax
    je          .Lremainder

.Lvec_loop:
    vmovupd     ymm0, [r8]              # x[i..i+3]
    vmovupd     ymm1, [r9]              # y[i..i+3]
    vmulpd      ymm0, ymm0, ymm1
    vaddpd      ymm2, ymm2, ymm0

    vmovupd     ymm0, [r8 + 32]         # x[i+4..i+7]
    vmovupd     ymm1, [r9 + 32]         # y[i+4..i+7]
    vmulpd      ymm0, ymm0, ymm1
    vaddpd      ymm3, ymm3, ymm0

    add         r8,  64
    add         r9,  64
    dec         rax
    jne         .Lvec_loop

.Lremainder:
    test        edi, edi
    je          .Lreduce

.Lsca_loop:
    vmovsd      xmm0, [r8]              # x[i]
    vmulsd      xmm0, xmm0, [r9]        # x[i] * y[i]
    vaddsd      xmm4, xmm4, xmm0
    add         r8,  8
    add         r9,  8
    dec         edi
    jne         .Lsca_loop

.Lreduce:
    # combine the two vector accumulators
    vaddpd      ymm2, ymm2, ymm3        # lanes: a0 a1 a2 a3
    vextractf128 xmm0, ymm2, 1           # lanes: a2 a3
    vaddpd      xmm0, xmm0, xmm2        # lanes: a0+a2, a1+a3
    vhaddpd     xmm0, xmm0, xmm0        # lane0 = (a0+a2)+(a1+a3) = vector total

    # add the scalar remainder total
    vaddsd      xmm0, xmm0, xmm4

    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
