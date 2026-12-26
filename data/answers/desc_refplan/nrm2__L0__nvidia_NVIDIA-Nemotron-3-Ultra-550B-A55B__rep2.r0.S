.globl nrm2
.type nrm2, @function
nrm2:
    /* rdi = n, rsi = x */
    mov     rax, rdi                # rax = n
    and     rax, -4                 # rax = n & -4  (number of elements for vector loop)

    vxorpd  ymm0, ymm0, ymm0        # vector accumulator = 0
    test    rax, rax
    jz      .L_scalar               # if n < 4, skip vector loop

    xor     rcx, rcx                # rcx = element index
.L_vector:
    vmovupd ymm1, [rsi + rcx*8]     # load 4 doubles (unaligned)
    vmulpd  ymm1, ymm1, ymm1        # square
    vaddpd  ymm0, ymm0, ymm1        # accumulate
    add     rcx, 4
    cmp     rcx, rax
    jl      .L_vector

.L_scalar:
    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 xmm1, ymm0, 1      # upper 128 bits
    vaddpd  xmm0, xmm0, xmm1        # add upper to lower (now two partial sums)
    vhaddpd xmm0, xmm0, xmm0        # horizontal add: xmm0[0] = sum of the two

    /* Scalar tail loop */
    cmp     rcx, rdi
    jge     .L_sqrt

.L_scalar_loop:
    vmovsd  xmm1, [rsi + rcx*8]     # load one double
    vmulsd  xmm1, xmm1, xmm1        # square
    vaddsd  xmm0, xmm0, xmm1        # accumulate
    inc     rcx
    cmp     rcx, rdi
    jl      .L_scalar_loop

.L_sqrt:
    vsqrtsd xmm0, xmm0, xmm0        # sqrt of low lane
    vzeroupper                      # clear upper ymm state
    ret

.size nrm2, .-nrm2
