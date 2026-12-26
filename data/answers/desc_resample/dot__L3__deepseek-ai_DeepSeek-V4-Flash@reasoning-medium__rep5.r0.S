    .text
    .globl dot
dot:
    # rdi = n (long), rsi = x (const double*), rdx = y (const double*)
    # Return double in xmm0

    vxorpd %ymm1, %ymm1, %ymm1      # vector accumulator = 0 (4 doubles)
    vxorpd %xmm3, %xmm3, %xmm3      # scalar accumulator for tail = 0

    mov %rdi, %rcx                  # rcx = n (remaining count)
    cmp $4, %rcx
    jl .Ltail

.Lvector_loop:
    vmovupd (%rsi), %ymm0           # load 4 doubles from x
    vmovupd (%rdx), %ymm2           # load 4 doubles from y
    vmulpd %ymm2, %ymm0, %ymm0      # multiply elementwise
    vaddpd %ymm0, %ymm1, %ymm1      # accumulate

    add $32, %rsi
    add $32, %rdx
    sub $4, %rcx
    cmp $4, %rcx
    jge .Lvector_loop

.Ltail:
    test %rcx, %rcx
    jle .Lsum

.Ltail_loop:
    vmovsd (%rsi), %xmm0
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Ltail_loop

.Lsum:
    # horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm0   # high 2 doubles
    vextractf128 $0, %ymm1, %xmm2   # low 2 doubles
    vaddpd %xmm0, %xmm2, %xmm0      # [low0+high0, low1+high1]

    vmovhlps %xmm0, %xmm0, %xmm1    # xmm1[63:0] = xmm0[127:64]
    vaddsd %xmm1, %xmm0, %xmm0      # scalar sum of the two doubles

    vaddsd %xmm3, %xmm0, %xmm0      # add scalar tail sum

    ret
