.section .text
.globl dot
.type dot, @function
dot:
    # double dot(long n, const double *x, const double *y)
    # rdi = n, rsi = x, rdx = y
    # Return value in xmm0

    testq   %rdi, %rdi
    jle     .Lreturn_zero         # Handle n <= 0 (though n >= 1 per spec)

    # Zero two 256-bit accumulators (4 doubles each = 8 doubles per iter)
    vxorpd  %ymm0, %ymm0, %ymm0   # acc0
    vxorpd  %ymm1, %ymm1, %ymm1   # acc1

    movq    %rdi, %rcx
    shrq    $3, %rcx              # rcx = n / 8 (iterations for 2 YMM registers)
    jz      .Lremainder           # If n < 8, skip vector loop

    .p2align 4
.Lvector_loop:
    # Load 4 doubles from x and y (first half)
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    # Multiply and accumulate into acc0
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Load next 4 doubles from x and y (second half)
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    # Multiply and accumulate into acc1
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $64, %rsi             # Advance pointers by 8 doubles (64 bytes)
    addq    $64, %rdx
    decq    %rcx
    jnz     .Lvector_loop

    # Combine the two vector accumulators
    vaddpd  %ymm1, %ymm0, %ymm0   # ymm0 now holds 4 partial sums

.Lremainder:
    # Handle remaining 0-7 elements (n % 8)
    andq    $7, %rdi              # rdi = n % 8
    jz      .Lhorizontal_sum      # No remainder

    # Scalar cleanup using XMM registers
    vxorpd  %xmm1, %xmm1, %xmm1   # Scalar accumulator
    movq    %rdi, %rcx            # Remainder count
    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm2         # Load x[i]
    vmulsd  (%rdx), %xmm2, %xmm2  # Multiply by y[i]
    vaddsd  %xmm2, %xmm1, %xmm1   # Accumulate
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

    # Add scalar remainder to lower 64 bits of vector accumulator
    vextractf128 $0, %ymm0, %xmm0 # xmm0 = lower 2 partial sums (sum0, sum1)
    vaddsd  %xmm1, %xmm0, %xmm0   # Add scalar sum to sum0
    vextractf128 $1, %ymm0, %xmm1 # xmm1 = upper 2 partial sums (sum2, sum3)
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [sum0+sum2, sum1+sum3]
    jmp     .Lfinal_hadd

.Lhorizontal_sum:
    # No remainder: ymm0 contains 4 partial sums
    vextractf128 $0, %ymm0, %xmm0 # xmm0 = [sum0, sum1]
    vextractf128 $1, %ymm0, %xmm1 # xmm1 = [sum2, sum3]
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [sum0+sum2, sum1+sum3]

.Lfinal_hadd:
    # Horizontal add of the two doubles in xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[63:0] = sum0+sum2+sum1+sum3
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
