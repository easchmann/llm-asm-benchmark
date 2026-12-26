.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # double nrm2(long n, const double *x)
    # %rdi = n, %rsi = x
    # Return value in %xmm0

    movq    %rdi, %rcx            # copy n to counter
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator (4 doubles)

    # Main vector loop: process 4 doubles per iteration
.Lvector_loop:
    cmpq    $4, %rcx
    jl      .Ltail_loop
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lvector_loop

    # Scalar tail loop: process 1 double per iteration
.Ltail_loop:
    testq   %rcx, %rcx
    jz      .Lreduce
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # add to low lane of accumulator
    addq    $8, %rsi
    decq    %rcx
    jmp     .Ltail_loop

    # Final reduction
.Lreduce:
    # Horizontal sum of the 4 lanes in %ymm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits -> %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # %xmm0 = [sum0+sum2, sum1+sum3]
    vhaddpd %xmm0, %xmm0, %xmm0       # %xmm0 = [total_sum, total_sum]

    # Square root of the low double
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

.size nrm2, .-nrm2
