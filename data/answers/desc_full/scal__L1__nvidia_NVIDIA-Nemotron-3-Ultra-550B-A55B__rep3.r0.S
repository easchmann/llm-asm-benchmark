.text
.globl scal
.type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Lend

    # Broadcast scalar a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles per iteration (AVX 256-bit)
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n / 4
    testq   %rcx, %rcx
    jz      .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # multiply by a
    vmovupd %ymm1, (%rsi)         # store back
    addq    $32, %rsi             # advance pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    andq    $3, %rdi              # rdi = n % 4
    jz      .Lend

    # Scalar loop for remaining 1-3 elements
.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    ret

.size scal, .-scal
