# double nrm2(long n, const double *x)
# GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
#
# Arguments:  rdi = n (>= 1), rsi = pointer to n doubles
# Returns:    sqrt(sum_{i=0}^{n-1} x[i]^2) in xmm0
#
# Strategy: accumulate pairwise squares into two independent 2-lane
# SIMD accumulators, handle the odd tail element scalar, then do a
# careful scalar horizontal reduction. Uses only SSE2, which is
# guaranteed available on every x86-64 machine.

    .text
    .globl  nrm2
    .type   nrm2, @function
    .align  16
nrm2:
    # Zero out both accumulators completely (both lanes each).
    xorpd   %xmm0, %xmm0            # acc0: squares of elements 2k, 2k+1
    xorpd   %xmm1, %xmm1            # acc1: squares of tail elements
    xorpd   %xmm3, %xmm3            # scratch, fully zeroed

    # rcx = number of 2-element blocks, r8 = remainder (0 or 1)
    mov     %rdi, %rcx
    shr     $1, %rcx
    mov     %rdi, %r8
    and     $1, %r8

    # Skip the vector loop entirely when there are no full pairs
    # (n < 2).  Zeroing rcx below also protects against any endcase
    # where the loop would otherwise be entered with a zero counter.
    xorpd   %xmm2, %xmm2            # waste-free scratch init placeholder
    test    %rcx, %rcx
    jz      .Ltail

.Lloop:
    movupd  (%rsi), %xmm2           # load two doubles (x may be unaligned)
    mulpd   %xmm2, %xmm2            # square them
    addpd   %xmm2, %xmm0            # accumulate into acc0 lanes 0/1
    add     $16, %rsi
    dec     %rcx
    jnz     .Lloop

.Ltail:
    test    %r8, %r8
    jz      .Lreduce
.Ltail_loop:
    movsd   (%rsi), %xmm2           # load one tail element
    mulsd   %xmm2, %xmm2            # square it
    addsd   %xmm2, %xmm1            # accumulate into a separate scalar
    add     $8, %rsi                # accumulator (lane 0 of xmm1)
    dec     %r8
    jnz     .Ltail_loop

.Lreduce:
    # xmm0 = (s0, s1) where s0, s1 are pair sums.
    # Collect the high lane into xmm2, then add everything scalar-wise.
    movhlps %xmm0, %xmm2            # xmm2[63:0] = s1
    addsd   %xmm2, %xmm0            # xmm0[63:0] = s0 + s1
    addsd   %xmm1, %xmm0            # += tail sum
    sqrtsd  %xmm0, %xmm0            # sqrt of the total

    ret
    .size   nrm2, .-nrm2
