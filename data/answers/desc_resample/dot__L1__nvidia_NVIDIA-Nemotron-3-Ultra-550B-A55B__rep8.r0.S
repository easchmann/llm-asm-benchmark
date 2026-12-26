.section .text
.globl dot
.type dot, @function
dot:
    # double dot(long n, const double *x, const double *y)
    # rdi = n, rsi = x, rdx = y
    # Return value in xmm0

    # If n < 8, use scalar loop
    cmp $8, %rdi
    jl .L_scalar

    # Vector loop: process 8 doubles per iteration (2 YMM registers)
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator 0 (lanes 0,2,4,6...)
    vxorpd %ymm1, %ymm1, %ymm1      # accumulator 1 (lanes 1,3,5,7...)

.L_vector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2      # ymm2 = x[i..i+3] * y[i..i+3]
    vaddpd %ymm2, %ymm0, %ymm0      # acc0 += ymm2

    # Load next 4 doubles
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2      # ymm2 = x[i+4..i+7] * y[i+4..i+7]
    vaddpd %ymm2, %ymm1, %ymm1      # acc1 += ymm2

    add $64, %rsi                   # advance pointers by 8 doubles (64 bytes)
    add $64, %rdx
    sub $8, %rdi                    # decrement count by 8
    cmp $8, %rdi
    jge .L_vector_loop

    # Combine the two vector accumulators
    vaddpd %ymm1, %ymm0, %ymm0      # ymm0 now holds 4 partial sums

    # Horizontal sum of ymm0 (4 lanes) -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits (lanes 2,3)
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [lane0+lane2, lane1+lane3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of all 4 lanes

    # Process remainder elements (0-7)
    test %rdi, %rdi
    jz .L_return

    vxorpd %xmm2, %xmm2, %xmm2      # scalar remainder accumulator

.L_remainder_loop:
    vmovsd (%rsi), %xmm3
    vmovsd (%rdx), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_remainder_loop

    # Add remainder sum to vector sum
    vaddsd %xmm2, %xmm0, %xmm0

.L_return:
    ret

.L_scalar:
    # Scalar fallback for n < 8
    vxorpd %xmm0, %xmm0, %xmm0
    test %rdi, %rdi
    jz .L_return
.L_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_scalar_loop
    ret

.size dot, .-dot
