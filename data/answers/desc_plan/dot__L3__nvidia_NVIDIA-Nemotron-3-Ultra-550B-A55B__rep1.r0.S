.section .text
.globl dot
.type dot, @function

dot:
    # Zero the scalar accumulator (return value in xmm0)
    vxorpd  %xmm0, %xmm0, %xmm0

    # rcx = n / 4  (number of 4‑element vectors)
    # r8  = n % 4  (remainder elements)
    movq    %rdi, %rcx
    shrq    $2, %rcx
    movq    %rdi, %r8
    andq    $3, %r8

    # If no full vectors, skip to scalar remainder
    testq   %rcx, %rcx
    jz      .Lremainder

    # Two 256‑bit accumulators (ymm0, ymm1)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    # r9 = rcx / 2  (number of 8‑element pairs)
    movq    %rcx, %r9
    shrq    %r9
    testq   %r9, %r9
    jz      .Lsingle_vector

.Lpair_loop:
    # First 4 doubles
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Next 4 doubles
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %r9
    jne     .Lpair_loop

.Lsingle_vector:
    # If rcx was odd, process one more 4‑element vector
    testq   $1, %rcx
    jz      .Lcombine
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx

.Lcombine:
    # Add the two accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal reduction of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add low + high -> 4 partial sums
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> total sum in both lanes

.Lremainder:
    # Process remaining 0‑3 elements with scalar SSE2
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Lscalar_loop

.Ldone:
    ret

.size dot, .-dot
