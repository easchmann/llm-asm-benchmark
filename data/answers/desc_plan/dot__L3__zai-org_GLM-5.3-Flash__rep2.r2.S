# double dot(long n, const double *x, const double *y)
# AT&T syntax, x86-64 System V, GNU assembler.
# Uses AVX (YMM) for the vector body, SSE2 scalar for the tail.
# n >= 1 guaranteed.

        .text
        .globl  dot
        .type   dot, @function
dot:
        # Inputs: RDI = n, RSI = x, RDX = y
        # RDI: remaining element count
        # RSI: current pointer into x
        # RDX: current pointer into y
        # YMM0/YMM1: two independent vector accumulators (4 doubles each)
        # XMM4: scalar accumulator for the tail (at most 3 elements)

        vpxor   %ymm0, %ymm0, %ymm0        # accumulator A = 0
        vpxor   %ymm1, %ymm1, %ymm1        # accumulator B = 0
        vpxor   %xmm4, %xmm4, %xmm4        # scalar tail accumulator = 0

        # ---- main vector loop: 2 blocks of 4 doubles per iteration ----
        cmpq    $8, %rdi
        jl      .Lvec4
.Lvec8:
        vmovupd (%rsi), %ymm2              # x[i..i+3]
        vmovupd (%rdx), %ymm3              # y[i..i+3]
        vmulpd  %ymm2, %ymm3, %ymm2        # products
        vaddpd  %ymm2, %ymm0, %ymm0        # acc A += products

        vmovupd 32(%rsi), %ymm2            # x[i+4..i+7]
        vmovupd 32(%rdx), %ymm3            # y[i+4..i+7]
        vmulpd  %ymm2, %ymm3, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1        # acc B += products

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lvec8

.Lvec4:
        # ---- one leftover block of 4 doubles, if any ----
        cmpq    $4, %rdi
        jl      .Ltail
        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0        # acc A += products
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

.Ltail:
        # ---- scalar tail loop: RDI elements remain (0..3) ----
        testq   %rdi, %rdi
        je      .Lreduce
.Ltail_loop:
        movsd   (%rsi), %xmm2
        mulsd   (%rdx), %xmm2
        addsd   %xmm2, %xmm4
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltail_loop

.Lreduce:
        # combine the two vector accumulators, then horizontally
        # reduce the 4 partial sums.
        # IMPORTANT: vextractf128 must happen BEFORE vzeroupper,
        # since vzeroupper zeroes the upper halves of all YMM registers.
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1  # high pair -> xmm1 (must precede vzeroupper)
        vzeroupper                     # now safe before legacy SSE below
        addpd   %xmm1, %xmm0           # pair the two partial sums
        movhlps %xmm0, %xmm1           # xmm1 = high double of xmm0
        addsd   %xmm1, %xmm0           # xmm0 = total of vector part
        addsd   %xmm4, %xmm0           # fold in the scalar tail sum
        ret

        .size   dot, .-dot
