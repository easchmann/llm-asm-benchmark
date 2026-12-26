.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    # Return:
    #   xmm0 = dot product (double)

    mov     %rdi, %rcx            # rcx = loop counter (n)
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator 1
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator 2
    vxorpd  %ymm3, %ymm3, %ymm3   # accumulator 3

    cmp     $16, %rcx
    jl      .L_remainder_ymm      # if n < 16, skip main vector loop

.L_main_loop:
    # Load 4 YMM registers (16 doubles) from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Load 4 YMM registers from y
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    # Multiply pairs
    vmulpd  %ymm8,  %ymm4,  %ymm4
    vmulpd  %ymm9,  %ymm5,  %ymm5
    vmulpd  %ymm10, %ymm6,  %ymm6
    vmulpd  %ymm11, %ymm7,  %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    # Advance pointers (16 * 8 = 128 bytes)
    add     $128, %rsi
    add     $128, %rdx
    sub     $16, %rcx
    cmp     $16, %rcx
    jge     .L_main_loop

.L_remainder_ymm:
    # Handle remaining 0-15 elements, 4 at a time (YMM)
    cmp     $4, %rcx
    jl      .L_remainder_xmm

.L_loop_ymm4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .L_loop_ymm4

.L_remainder_xmm:
    # Handle remaining 0-3 elements, 2 at a time (XMM)
    cmp     $2, %rcx
    jl      .L_remainder_scalar

.L_loop_xmm2:
    vmovupd (%rsi), %xmm4
    vmovupd (%rdx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0   # accumulate into low lane of ymm0
    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %rcx
    cmp     $2, %rcx
    jge     .L_loop_xmm2

.L_remainder_scalar:
    # Handle final 0-1 element
    test    %rcx, %rcx
    jz      .L_reduce
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

.L_reduce:
    # Reduce 4 YMM accumulators to one YMM (ymm0)
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1     # extract high 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0  # add high to low (xmm0 now has 2 partial sums)
    vhaddpd      %xmm0, %xmm0, %xmm0  # horizontal add: xmm0[63:0] = total sum

    ret

.size dot, .-dot
