.section .text
.globl scal
.type scal, @function
.align 16
scal:
    # void scal(long n, double a, double *x)
    # RDI = n
    # XMM0 = a
    # RSI = x

    testq   %rdi, %rdi
    jle     .Lend

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized loop: process 4 doubles (256 bits) per iteration
    movq    %rdi, %rcx
    shrq    $2, %rcx          # rcx = n / 4
    je      .Lremainder

    .align 16
.Lvector_loop:
    vmovupd (%rsi), %ymm1          # Load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1    # Multiply by scalar
    vmovupd %ymm1, (%rsi)          # Store 4 doubles (unaligned)
    addq    $32, %rsi              # Advance pointer by 4 * 8 bytes
    decq    %rcx
    jne     .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements (n % 4)
    andq    $3, %rdi
    je      .Lend

    # Transition from VEX (YMM) to legacy SSE (XMM) cleanly
    vzeroupper

    # Scalar cleanup loop
.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lscalar_loop

.Lend:
    ret

.size scal, .-scal
