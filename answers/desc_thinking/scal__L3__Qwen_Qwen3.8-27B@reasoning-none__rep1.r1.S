    .globl scal
    .text
    .p2align 4

scal:
    # System V: rdi=n, xmm0=a, rsi=x
    mov     r12, rdi          # r12 = n
    mov     r13, rsi          # r13 = x
    movsd   xmm1, xmm0        # xmm1 = a

    # Broadcast 'a' to both double lanes of ymm1
    vmovddup ymm1, xmm1       # ymm1 = [a, a]

    # Main loop: process 2 elements at a time
    cmp     r12, 2
    jb      .scalar_remainder

.loop_avx:
    vmovupd ymm0, [r13]
    vmulpd  ymm0, ymm0, ymm1
    vmovupd [r13], ymm0
    add     r13, 16
    sub     r12, 2
    cmp     r12, 2
    jae     .loop_avx

.scalar_remainder:
    test    r12, r12
    je      .end

    vmulsd  xmm0, [r13], xmm1
    vmovsd  [r13], xmm0

.end:
    ret
