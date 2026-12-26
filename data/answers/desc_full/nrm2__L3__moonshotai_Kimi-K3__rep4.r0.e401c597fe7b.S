    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function
# double nrm2(long n /* %rdi */, const double *x /* %rsi */)
# Returns sqrt(sum(x[i]^2)) in %xmm0.
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1       # accumulator 1

    movq    %rdi, %rax
    shrq    $3, %rax                  # number of 8-element blocks
    je      .Lreduce

    .p2align 4
.Lmain_loop:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2       # squares
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    subq    $1, %rax
    jne     .Lmain_loop

.Lreduce:
    # combine the two 256-bit accumulators, then fold to a scalar
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # %xmm0 = sum so far

    # handle remaining n % 8 elements
    movq    %rdi, %rcx
    andq    $7, %rcx
    je      .Lsqrt

    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    subq    $1, %rcx
    jne     .Ltail_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0       # sqrt of total sum of squares
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
