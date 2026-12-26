# double nrm2(long n, const double *x)
# Returns sqrt(sum_{i=0}^{n-1} x[i]^2).
#
# System V AMD64 ABI (Linux), AT&T syntax, GNU assembler.
# Uses AVX2 for the vector body (4 doubles per iteration) and
# SSE2-class scalar math (mulsd/addsd/sqrtsd within XMM) for the
# remainder and final horizontal reduction. No AVX-512. No calls.
#
# Registers:
#   rdi = n, rsi = x (arguments)
#   rax = scratch (remainder count)
#   r8  = number of doubles left for the vector loop
#   ymm0/xmm0 = vector accumulator
#   xmm2      = scalar accumulator (remainder elements)

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0        # vector accumulator
    vxorpd  %xmm2, %xmm2, %xmm2        # scalar accumulator for tail

    # Compute how many full 4-double blocks can be processed:
    #   rem = n & 3, vec_count = n - rem
    movq    %rdi, %rax
    andq    $3, %rax                   # rem = n % 4
    movq    %rdi, %r8
    subq    %rax, %r8                  # vec_count = n - rem

    # Process the trailing/leading remainder scalar-style first.
    testq   %rax, %rax
    jz      .Lvec_loop
.Lrem_loop:
    movsd   (%rsi), %xmm1              # load x[i]
    mulsd   %xmm1, %xmm1               # square it
    addsd   %xmm1, %xmm2               # accumulate
    addq    $8, %rsi
    decq    %rax
    jne     .Lrem_loop

.Lvec_loop:
    cmpq    $4, %r8
    jb      .Lreduce
.Lvec_body:
    vmovupd (%rsi), %ymm1             # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1       # squares (element-wise)
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $32, %rsi
    subq    $4, %r8
    jne     .Lvec_body

.Lreduce:
    # Horizontal reduction of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # lane 0 + lane 2, lane 1 + lane 3
    vunpckhpd %xmm0, %xmm0, %xmm1     # broadcast lane 1
    vaddsd  %xmm1, %xmm0, %xmm0       # fully reduced vector sum
    vaddsd  %xmm2, %xmm0, %xmm0       # add tail contribution

    # Final square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size   nrm2, .-nrm2
