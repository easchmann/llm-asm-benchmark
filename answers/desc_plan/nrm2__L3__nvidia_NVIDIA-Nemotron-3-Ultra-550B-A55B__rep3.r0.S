# double nrm2(long n, const double *x)
# Compute the Euclidean norm (2-norm) of a double-precision vector.
# System V AMD64 ABI: n in RDI, x in RSI, returns double in XMM0.
# Uses AVX2 (256-bit YMM registers). No AVX-512.

.section .text
.align 16
.globl nrm2
.type nrm2, @function

nrm2:
    # ------------------------------------------------------------------
    # Register usage:
    #   RDI  - original n (preserved for remainder calculation)
    #   RSI  - pointer to current element (advanced)
    #   RCX  - loop counter (vector iterations, then remainder count)
    #   YMM0 - vector accumulator (4 doubles)
    #   YMM1 - temporary vector register
    #   XMM0 - scalar accumulator after reduction; final result
    #   XMM1 - temporary scalar register for remainder
    # ------------------------------------------------------------------

    # Zero the vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles (32 bytes) per iteration
    mov     %rdi, %rcx
    shr     $2, %rcx                 # rcx = n / 4
    test    %rcx, %rcx
    jz      .Lremainder_setup        # skip vector loop if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1            # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1      # square each element
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate
    add     $32, %rsi                # advance pointer by 4*8 bytes
    dec     %rcx
    jnz     .Lvector_loop

# ----------------------------------------------------------------------
# Horizontal reduction of YMM0 (4 partial sums) -> scalar in XMM0 low 64 bits
# ----------------------------------------------------------------------
.Lremainder_setup:
    vextractf128 $1, %ymm0, %xmm1    # high 128 bits -> xmm1
    vaddpd       %xmm1, %xmm0, %xmm0 # add low + high 128 bits
    vhaddpd      %xmm0, %xmm0, %xmm0 # horizontal add -> sum in xmm0[63:0]

# ----------------------------------------------------------------------
# Remainder loop: process remaining 0..3 elements (scalar)
# ----------------------------------------------------------------------
    mov     %rdi, %rcx
    and     $3, %rcx                 # rcx = n % 4
    test    %rcx, %rcx
    jz      .Lsqrt                   # no remainder

.Lremainder_loop:
    vmovsd  (%rsi), %xmm1            # load one double
    vmulsd  %xmm1, %xmm1, %xmm1      # square
    vaddsd  %xmm1, %xmm0, %xmm0      # add to scalar sum
    add     $8, %rsi                 # advance pointer by 8 bytes
    dec     %rcx
    jnz     .Lremainder_loop

# ----------------------------------------------------------------------
# Final square root
# ----------------------------------------------------------------------
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0      # sqrt(sum) -> xmm0
    vzeroupper                       # clear upper YMM state for ABI compliance
    ret

.size nrm2, .-nrm2
