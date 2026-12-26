    .globl scal
    .type scal, @function
scal:
    # %rdi = n (n >= 1), %xmm0 = a, %rsi = x

    vbroadcastsd %xmm0, %ymm2     # ymm2 = [a, a, a, a]

    cmpq $4, %rdi
    jl 2f                          # if n < 4, skip vector loop

    movq %rdi, %rcx
    shrq $2, %rcx                  # rcx = n / 4
1:                                 # vector loop
    vmovupd (%rsi), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    decq %rcx
    jg  1b

2:
    andq $3, %rdi                  # n %= 4 (remaining count)
    jz 4f

3:                                 # scalar tail loop
    vmovsd (%rsi), %xmm0
    vmulsd %xmm0, %xmm2, %xmm0
    vmovsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rdi
    jg  3b

4:
    vzeroupper
    ret
