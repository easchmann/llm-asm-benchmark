# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2 for i in [0,n)).
# Uses AVX (256-bit) for the main loop, scalar ops for the tail.
# AT&T syntax, System V AMD64 ABI, Linux.

    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # %rdi = n, %rsi = x, result in %xmm0

    # Note: when n < 4 we skip the vector loop entirely and the
    # horizontal reduction, so the scalar accumulator must start
    # at zero here.
    vxorpd          %xmm0, %xmm0, %xmm0
    vxorpd          %xmm4, %xmm4, %xmm4

    # r8 = n & 3          (tail element count)
    movq            %rdi, %r8
    andq            $3, %r8

    # r9 = n - (n & 3)     (vectorized element count, multiple of 4)
    movq            %rdi, %r9
    subq            %r8, %r9

    # r10 = vectorized count / 4   (number of 4-double blocks)
    movq            %r9, %r10
    shrq            $2, %r10

    testq           %r10, %r10
    jz              .Lscalar_tail

.Lvector_loop:
    vmovupd         (%rsi), %ymm0       # load 4 doubles
    vmulpd          %ymm0, %ymm0, %ymm0 # square them
    vaddpd          %ymm0, %ymm4, %ymm4 # accumulate
    addq            $32, %rsi
    decq            %r10
    jnz             .Lvector_loop

    # Horizontal reduction of the 4 partial sums in ymm4:
    # ymm4 = [ s0 s1 s2 s3 ]
    vextractf128    $1, %ymm4, %xmm0    # xmm0 = [ s2 s3 ]
    vaddpd          %xmm0, %xmm4, %xmm4 # xmm4 = [ s0+s2 s1+s3 ]
    vhaddpd         %xmm4, %xmm4, %xmm4 # xmm4 = [ s0+s1+s2+s3 (both lanes) ]
    vmovapd         %xmm4, %xmm0        # xmm0 = partial sum

.Lscalar_tail:
    testq           %r8, %r8
    jz              .Lfinish

.Ltail_loop:
    vmovsd          (%rsi), %xmm1       # x[i]
    vmulsd          %xmm1, %xmm1, %xmm1 # x[i] * x[i]
    vaddsd          %xmm1, %xmm0, %xmm0
    addq            $8, %rsi
    decq            %r8
    jnz             .Ltail_loop

.Lfinish:
    vsqrtsd         %xmm0, %xmm0, %xmm0
    ret

    .size   nrm2, . - nrm2
    .section .note.GNU-stack,"",@progbits
