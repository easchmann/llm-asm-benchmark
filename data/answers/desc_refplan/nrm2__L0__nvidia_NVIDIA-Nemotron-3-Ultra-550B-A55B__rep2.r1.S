.globl nrm2
.type nrm2, @function
nrm2:
    /* rdi = n, rsi = x */
    movq    %rdi, %rax                # rax = n
    andq    $-4, %rax                 # rax = n & -4  (number of elements for vector loop)

    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator = 0
    testq   %rax, %rax
    jz      .L_scalar                 # if n < 4, skip vector loop

    xorq    %rcx, %rcx                # rcx = element index
.L_vector:
    vmovupd (%rsi, %rcx, 8), %ymm1    # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1       # square
    vaddpd  %ymm0, %ymm1, %ymm0       # accumulate
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_vector

.L_scalar:
    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1     # upper 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # add upper to lower (now two partial sums)
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add: xmm0[0] = sum of the two

    /* Scalar tail loop */
    cmpq    %rdi, %rcx
    jge     .L_sqrt

.L_scalar_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm1    # load one double
    vmulsd  %xmm1, %xmm1, %xmm1       # square
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .L_scalar_loop

.L_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0       # sqrt of low lane
    vzeroupper                        # clear upper ymm state
    ret

.size nrm2, .-nrm2
