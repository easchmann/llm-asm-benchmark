# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
# inputs:  n -> RDI, x -> RSI, y -> RDX
# output:  dot product in XMM0 (low double)
#
# Plain AVX (256-bit) for the main loop, scalar VEX double ops for the
# tail and the horizontal reduction. No AVX-512, no FMA assumed.
# Arrays may be arbitrarily aligned; only unaligned-friendly moves used.

    .text
    .globl  dot
    .type   dot, @function

dot:
    # --- setup: split n into block count and tail count ---
    movq    %rdi, %r10              # r10 = n
    movq    %rdi, %r11              # r11 = n
    shrq    $2, %r10                # r10 = n >> 2  (number of 4-double blocks)
    andq    $3, %r11                # r11 = n & 3   (leftover elements 0..3)

    # zero the vector accumulator (VEX form, all 256 bits)
    vxorpd  %ymm0, %ymm0, %ymm0

    # --- main vector loop: 4 doubles per iteration, 32-byte stride ---
    testq   %r10, %r10
    jz      .Ltail
.Lblock:
    vmovupd (%rsi), %ymm1           # ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2           # ymm2 = y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0     # acc += products
    addq    $32, %rsi               # advance x by 4 doubles
    addq    $32, %rdx               # advance y by 4 doubles
    decq    %r10
    jnz     .Lblock

    # --- scalar tail loop: n & 3 remaining elements, 8-byte stride ---
.Ltail:
    testq   %r11, %r11
    jz      .Lreduce
.Lelem:
    vmovsd  (%rsi), %xmm1           # xmm1 = x[i]      (only valid elements)
    vmovsd  (%rdx), %xmm2           # xmm2 = y[i]
    vmulsd  %xmm2, %xmm1, %xmm1     # xmm1 = x[i]*y[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate into lane 0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r11
    jnz     .Lelem

    # --- horizontal reduction of the 4 lanes of YMM0 ---
    # lane0 also holds the tail partials; every lane must be summed.
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = (lane2, lane3)
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = (l0+l2, l1+l3) = (a, b)
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = (b, b)  (high lane broadcast)
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[63:0] = a + b = total

    vzeroupper
    ret

    .size dot, .-dot
