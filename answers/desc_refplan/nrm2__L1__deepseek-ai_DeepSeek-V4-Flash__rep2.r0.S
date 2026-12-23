    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # return xmm0 = sqrt(sum(x[i]^2))

    # Align and compute loop counts
    movq    %rdi, %rax          # rax = n
    andq    $-4, %rax           # rax = n & ~3   (largest multiple of 4 <= n)

    vxorpd  %ymm0, %ymm0, %ymm0 # zero the vector accumulator

    # Vector loop
    xorl    %ecx, %ecx          # i = 0
    testq   %rax, %rax
    jz      .L_scalar_prep      # if vector count == 0, skip

.L_vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmulpd  %ymm1, %ymm1, %ymm1   # square
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $4, %rcx              # i += 4
    cmpq    %rax, %rcx
    jl      .L_vector_loop

.L_scalar_prep:
    # Reduce vector accumulator to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1  # upper 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # combine halves

    vunpckhpd %xmm0, %xmm0, %xmm1  # get high 64 bits of low quad
    vaddsd  %xmm1, %xmm0, %xmm0    # add

    # Scalar tail loop
    cmpq    %rdi, %rcx             # i < n?
    jge     .L_done

.L_scalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .L_scalar_loop

.L_done:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
