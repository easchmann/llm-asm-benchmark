.section .text
.global nrm2
.type nrm2, @function

nrm2:
    # RDI = n (long)
    # RSI = x (const double *)
    # Returns double in XMM0

    mov     rax, rdi            # rax = n
    mov     rdx, rax
    and     rdx, 7              # rdx = n % 8 (remainder)
    shr     rax, 3              # rax = n / 8 (vector loop count)
    test    rax, rax
    jz      .L_vector_done      # if n < 8, skip vector loop

    vxorpd  ymm0, ymm0, ymm0    # accumulator 0
    vxorpd  ymm1, ymm1, ymm1    # accumulator 1
    mov     rcx, rax            # rcx = loop counter

.L_vector_loop:
    vmovupd ymm2, [rsi]         # load first 4 doubles (32 bytes)
    vmulpd  ymm2, ymm2, ymm2    # square
    vaddpd  ymm0, ymm0, ymm2    # accumulate into ymm0

    vmovupd ymm2, 32[rsi]       # load next 4 doubles
    vmulpd  ymm2, ymm2, ymm2    # square
    vaddpd  ymm1, ymm1, ymm2    # accumulate into ymm1

    add     rsi, 64             # advance pointer by 8 doubles (64 bytes)
    dec     rcx
    jnz     .L_vector_loop

.L_vector_done:
    # Combine the two accumulators
    vaddpd  ymm0, ymm0, ymm1

    # Horizontal reduction of ymm0 to scalar in xmm0
    vextractf128 xmm1, ymm0, 1  # high 128 bits -> xmm1
    vaddpd  xmm0, xmm0, xmm1    # add low + high
    vhaddpd xmm0, xmm0, xmm0    # pairwise add: xmm0[0]+xmm0[1] -> xmm0[0], etc.
    vhaddpd xmm0, xmm0, xmm0    # final sum in xmm0[0]

    # Handle remainder elements (0-7)
    test    rdx, rdx
    jz      .L_sqrt             # no remainder

    mov     rcx, rdx            # rcx = remainder count

.L_remainder_loop:
    movsd   xmm1, [rsi]         # load one double
    mulsd   xmm1, xmm1          # square
    addsd   xmm0, xmm1          # accumulate into scalar sum (xmm0[0])
    add     rsi, 8              # advance by one double
    dec     rcx
    jnz     .L_remainder_loop

.L_sqrt:
    vsqrtsd xmm0, xmm0, xmm0    # sqrt(sum)
    ret

.size nrm2, .-nrm2
