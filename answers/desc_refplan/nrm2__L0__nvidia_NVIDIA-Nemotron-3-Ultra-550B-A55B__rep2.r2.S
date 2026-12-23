.globl nrm2
.type nrm2, @function
nrm2:
    /* rdi = n, rsi = x */
    movq    %rdi, %rax                # rax = n
    andq    $-4, %rax                 # rax = n & -4  (vector loop limit)
    movq    %rax, %r9                 # r9 = vector loop limit
    xorq    %r8, %r8                  # r8 = element index

    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator = 0
    testq   %r9, %r9
    jz      .L_scalar                 # if n < 4, skip vector loop

.L_vector:
    vmovupd (%rsi, %r8, 8), %ymm1     # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1       # square
    vaddpd  %ymm0, %ymm1, %ymm0       # accumulate
    addq    $4, %r8
    cmpq    %r9, %r8
    jl      .L_vector

.L_scalar:
    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1     # upper 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # add upper to lower (now two partial sums)
    vmovhlps %xmm0, %xmm0, %xmm1      # xmm1[0] = xmm0[1]
    vaddsd  %xmm1, %xmm0, %xmm0       # sum the two partial sums

    /* Scalar tail loop */
    cmpq    %rdi, %r8
    jge     .L_sqrt

.L_scalar_loop:
    vmovsd  (%rsi, %r8, 8), %xmm1     # load one double
    vmulsd  %xmm1, %xmm1, %xmm1       # square
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate
    incq    %r8
    cmpq    %rdi, %r8
    jl      .L_scalar_loop

.L_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0       # sqrt of low lane
    vzeroupper                        # clear upper ymm state
    ret

.size nrm2, .-nrm2
