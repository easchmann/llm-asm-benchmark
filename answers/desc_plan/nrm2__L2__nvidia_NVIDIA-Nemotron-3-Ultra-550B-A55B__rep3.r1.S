.section .text
.globl nrm2
.type nrm2, @function

nrm2:
    # RDI = n (long)
    # RSI = x (const double *)
    # Returns double in XMM0

    movq    %rdi, %rax            # rax = n
    movq    %rax, %rdx
    andq    $7, %rdx              # rdx = n % 8 (remainder)
    shrq    $3, %rax              # rax = n / 8 (vector loop count)

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator 1

    testq   %rax, %rax
    jz      .L_vector_done        # if n < 8, skip vector loop

    movq    %rax, %rcx            # rcx = loop counter

.L_vector_loop:
    vmovupd (%rsi), %ymm2         # load first 4 doubles (32 bytes)
    vmulpd  %ymm2, %ymm2, %ymm2   # square
    vaddpd  %ymm2, %ymm0, %ymm0   # accumulate into ymm0

    vmovupd 32(%rsi), %ymm2       # load next 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2   # square
    vaddpd  %ymm2, %ymm1, %ymm1   # accumulate into ymm1

    addq    $64, %rsi             # advance pointer by 8 doubles (64 bytes)
    decq    %rcx
    jnz     .L_vector_loop

.L_vector_done:
    # Combine the two accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal reduction of ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1 # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # add low + high
    vhaddpd %xmm0, %xmm0, %xmm0   # pairwise add: sum in both lanes of xmm0

    # Handle remainder elements (0-7)
    testq   %rdx, %rdx
    jz      .L_sqrt               # no remainder

    movq    %rdx, %rcx            # rcx = remainder count

.L_remainder_loop:
    movsd   (%rsi), %xmm1         # load one double
    mulsd   %xmm1, %xmm1          # square
    addsd   %xmm1, %xmm0          # accumulate into scalar sum (xmm0[0])
    addq    $8, %rsi              # advance by one double
    decq    %rcx
    jnz     .L_remainder_loop

.L_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   # sqrt(sum)
    ret

.size nrm2, .-nrm2
