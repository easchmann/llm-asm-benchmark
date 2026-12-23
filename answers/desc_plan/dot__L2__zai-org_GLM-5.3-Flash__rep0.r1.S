# double dot(long n, const double *x, const double *y)
# System V AMD64: rdi = n, rsi = x, rdx = y, return in xmm0.
# AVX (256-bit) vector body, SSE2 scalar remainder. No AVX-512. No calls.

    .text
    .globl dot
dot:
    # ymm0 = accumulator (4 doubles), start at zero
    vxorpd      %ymm0, %ymm0, %ymm0

    # Main loop: while n (rdi) >= 4, process 4 doubles per iteration.
.Lvector_loop:
    cmpq        $4, %rdi
    jl          .Lreduce
    vmovupd     (%rsi), %ymm1           # x[i..i+3]
    vmovupd     (%rdx), %ymm2           # y[i..i+3]
    vmulpd      %ymm2, %ymm1, %ymm1     # products
    vaddpd      %ymm1, %ymm0, %ymm0     # accumulate
    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %rdi
    jmp         .Lvector_loop

    # Reduce ymm0 (4-lane sum) to a scalar in xmm0.
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = {d2, d3}
    vaddpd      %xmm1, %xmm0, %xmm0     # xmm0 = {d0+d2, d1+d3}
    movhlps     %xmm0, %xmm1            # xmm1 = high lane (d1+d3)
    addsd       %xmm1, %xmm0            # xmm0 = full vector sum (low lane kept)

    # Scalar remainder loop: rdi = n mod 4 (0..3) elements left.
    testq       %rdi, %rdi
    jz          .Ldone
.Lscalar_loop_body:
    movsd       (%rsi), %xmm1
    mulsd       (%rdx), %xmm1
    addsd       %xmm1, %xmm0
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi
    jnz         .Lscalar_loop_body

.Ldone:
    vzeroupper
    ret
