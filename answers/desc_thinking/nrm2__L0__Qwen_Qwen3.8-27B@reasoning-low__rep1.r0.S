    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return: xmm0 = sqrt(sum(x[i]^2))

    # Split n into 4-element groups and remainder
    mov     rax, rdi
    shr     rax, 2              # rax = n / 4
    and     rdi, 3              # rdi = n % 4

    # Main vectorized loop: 4 doubles per iteration
    xorpd   ymm0, ymm0          # accumulator = 0

.Lloop:
    movupd  ymm1, [rsi]
    add     rsi, 32
    mulpd   ymm1, ymm1          # element-wise square
    addpd   ymm0, ymm1          # accumulate
    dec     rax
    jnz     .Lloop

    # Horizontal sum: reduce [a, b, c, d] to a+b+c+d
    movapd  xmm1, xmm0          # xmm1 = [a, b]
    vextractf128 ymm2, ymm0, 1  # ymm2 low = [c, d]
    movapd  xmm2, xmm2          # xmm2 = [c, d]
    addpd   xmm1, xmm2          # xmm1 = [a+c, b+d]
    movhlps xmm2, xmm1          # xmm2 = [b+d, a+c]
    addsd   xmm1, xmm2          # xmm1 = (a+c) + (b+d)
    movapd  xmm0, xmm1

    # Scalar tail: process remaining 0-3 elements
.Ltail_loop:
    test    rdi, rdi
    jz      .Lend
    movsd   xmm1, [rsi]
    add     rsi, 8
    mulsd   xmm1, xmm1
    addsd   xmm0, xmm1
    dec     rdi
    jmp     .Ltail_loop

.Lend:
    sqrtsd  xmm0, xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
