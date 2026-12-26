    .text
    .globl dot
dot:
    # System V calling convention:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Returns in xmm0

    xorps   %xmm0, %xmm0          # accumulator

    # If n < 4, go directly to scalar
    cmp     $4, %rdi
    jl      .Lscalar_only

    # Vector loop: process 4 doubles at a time
.Lvec:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmp     $4, %rdi
    jge     .Lvec

    # Reduce ymm0 to xmm0 (horizontal sum of 4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vzeroupper

    # If n == 0, done
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_only:
    # Scalar loop for remaining elements (n < 4)
.Lscalar:
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar

.Ldone:
    ret
.size dot, .-dot
