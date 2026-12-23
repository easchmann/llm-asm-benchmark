# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
# intput:  n -> RDI, x -> RSI, y -> RDX
# output:  dot product in XMM0 (low double)
#
# Uses plain AVX (256-bit) for the main loop, scalar VEX double ops
# for the tail and the horizontal reduction. No AVX-512, no FMA assumed.

    .text
    .globl dot
    .type  dot, @function

dot:
    # --- setup: split n into block count and tail count ---
    movq    %rdi, %r10              # r10 = n
    movq    %rdi, %r11              # r11 = n
    shrq    $2, %r10                # r10 = n >> 2  (number of 4-double blocks)
    andq    $3, %r11                # r11 = n & 3   (leftover elements)

    # zero the vector accumulator (VEX form, no false dependence)
    vxorpd  %ymm0, %ymm0, %ymm0

    # --- main vector loop: 4 doubles per iteration, 32-byte stride ---
    testq   %r10, %r10
    jz      .Ltail
.Lmain_loop:
    vmovupd (%rsi), %ymm1           # load x[i..i+3] (unaligned-safe)
    vmulpd  (%rdx), %ymm1, %ymm1    # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r10
    jnz     .Lmain_loop

    # --- scalar tail loop: n & 3 remaining elements, 8-byte stride ---
.Ltail:
    testq   %r11, %r11
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm2           # load x[i]
    vmulsd  (%rdx), %xmm2, %xmm2    # xmm2 = x[i] * y[i]
    vaddsd  %xmm2, %xmm0, %xmm0     # accumulate into lane 0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r11
    jnz     .Ltail_loop

    # --- horizontal reduction of the 4 lanes of YMM0 (incl. tail in lane 0) ---
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = (p2, p3)
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = (a, b) = (p0+tail+p2, p1+p3)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[63:0] = a + b = total
    # note: a single haddpd suffices for doubles (xmm holds 2 doubles);
    # two haddpd steps would double the result, so only one is used.

    vzeroupper
    ret

    .size dot, .-dot
