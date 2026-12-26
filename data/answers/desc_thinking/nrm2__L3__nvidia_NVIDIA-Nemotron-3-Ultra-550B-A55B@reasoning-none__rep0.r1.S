.section .text
.global nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x
nrm2:
    # Handle n <= 0 (though spec says n >= 1)
    testq   %rdi, %rdi
    jle     .L_return_zero

    # Initialize accumulator to zero
    vxorpd  %xmm0, %xmm0, %xmm0       # xmm0 = scalar sum

    # Align pointer to 32-byte boundary for aligned loads
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .L_aligned_start

    # Misaligned: process scalar elements until aligned
    # rax = offset in bytes (1..31)
    # number of elements to process = (32 - rax) / 8
    negq    %rax
    addq    $32, %rax
    shrq    $3, %rax                  # rax = elements to align (1..4)
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax                # don't process more than n
    subq    %rax, %rdi                # adjust remaining count

.L_scalar_align_loop:
    testq   %rax, %rax
    jz      .L_vector_loop
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rax
    jnz     .L_scalar_align_loop

    testq   %rdi, %rdi
    jle     .L_final_sqrt

.L_aligned_start:
    # Process 4 elements per iteration using YMM (AVX)
    vxorpd  %ymm1, %ymm1, %ymm1       # ymm1 = vector sum

.L_vector_loop:
    cmpq    $4, %rdi
    jl      .L_reduce_vector

    vmovapd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .L_vector_loop

    # Reduce ymm1 (4 elements) to scalar and add to xmm0
.L_reduce_vector:
    vextractf128 $1, %ymm1, %xmm2     # xmm2 = high 128 bits (elements 2,3)
    vaddpd  %xmm2, %xmm1, %xmm1       # xmm1 = [s0+s2, s1+s3]
    vmovapd %xmm1, %xmm2
    vshufpd $0b01, %xmm1, %xmm2, %xmm2  # xmm2 = [s1+s3, s0+s2]
    vaddsd  %xmm2, %xmm1, %xmm1       # xmm1[0] = sum of 4 elements
    vaddsd  %xmm1, %xmm0, %xmm0       # add to scalar accumulator

    # Process remaining 1-3 elements
.L_tail_loop:
    testq   %rdi, %rdi
    jz      .L_final_sqrt

    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jmp     .L_tail_loop

.L_final_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
