    .text
    .globl spark_cfldt
    .type spark_cfldt,@function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movapd  %xmm0, %xmm8        # save dx
    movapd  %xmm1, %xmm9        # save cfl
    xorpd   %xmm2, %xmm2        # max_rate = 0.0

    mov     %rdi, %rax
    imul    $56, %rax, %rax     # n * 56 (7 doubles * 8 bytes)
    add     %rsi, %rax          # end pointer
    mov     %rsi, %rdx          # current cell pointer

    mov     $0x7fffffffffffffff, %r8
    movq    %r8, %xmm10         # abs mask for doubles

.Lloop:
    cmp     %rax, %rdx
    jae     .Ldone

    movsd   0(%rdx), %xmm3      # density
    movsd   8(%rdx), %xmm4      # x-velocity
    movsd   32(%rdx), %xmm5     # pressure
    movsd   40(%rdx), %xmm6     # gamma

    mulsd   %xmm5, %xmm6        # gamma * pressure
    divsd   %xmm3, %xmm6        # / density
    sqrtsd  %xmm6, %xmm6        # sound speed

    andpd   %xmm10, %xmm4       # |vx|

    addsd   %xmm4, %xmm6        # |vx| + cs
    divsd   %xmm8, %xmm6        # (|vx| + cs) / dx

    maxsd   %xmm6, %xmm2        # update max_rate

    add     $56, %rdx
    jmp     .Lloop

.Ldone:
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jne     .Lnonzero

    # max_rate == 0 -> return DBL_MAX
    mov     $0x7fefffffffffffff, %rax
    movq    %rax, %xmm0
    ret

.Lnonzero:
    movapd  %xmm9, %xmm0        # cfl
    divsd   %xmm2, %xmm0        # cfl / max_rate
    ret

    .size spark_cfldt, .-spark_cfldt
