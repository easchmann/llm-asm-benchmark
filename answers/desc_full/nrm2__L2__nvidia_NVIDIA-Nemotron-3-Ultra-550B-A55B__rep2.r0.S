.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # double nrm2(long n, const double *x)
    # %rdi = n, %rsi = x
    # Return value in %xmm0

    movq    %rdi, %rcx            # copy n to counter
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator 0 (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator 1 (4 doubles)
    vxorpd  %xmm2, %xmm2, %xmm2   # scalar tail accumulator

    # Main vector loop: process 8 doubles (2 ymm) per iteration
.Lvector_loop_8:
    cmpq    $8, %rcx
    jl      .Lvector_loop_4
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    subq    $8, %rcx
    jmp     .Lvector_loop_8

    # Vector loop remainder: process 4 doubles (1 ymm) per iteration
.Lvector_loop_4:
    cmpq    $4, %rcx
    jl      .Ltail_loop
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lvector_loop_4

    # Scalar tail loop: process 1 double per iteration
.Ltail_loop:
    testq   %rcx, %rcx
    jz      .Lreduce
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rsi
    decq    %rcx
    jmp     .Ltail_loop

    # Final reduction
.Lreduce:
    # Combine the two vector accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Add scalar tail sum to the first lane of the vector accumulator
    vaddsd  %xmm2, %xmm0, %xmm0

    # Horizontal sum of the 4 lanes in %ymm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits -> %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # %xmm0 = [sum0+sum2, sum1+sum3]
    vhaddpd %xmm0, %xmm0, %xmm0       # %xmm0 = [total_sum, total_sum]

    # Square root of the low double
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret

.size nrm2, .-nrm2
