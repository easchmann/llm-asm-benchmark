.text
.globl nrm2
.type nrm2, @function
.align 16
nrm2:
    # Vector accumulators (4 x 256-bit)
    vxorpd   %ymm0, %ymm0, %ymm0
    vxorpd   %ymm1, %ymm1, %ymm1
    vxorpd   %ymm2, %ymm2, %ymm2
    vxorpd   %ymm3, %ymm3, %ymm3
    # Scalar accumulator for remainder
    vxorpd   %xmm4, %xmm4, %xmm4

    # Handle n == 0 (though problem says n >= 1)
    testq    %rdi, %rdi
    jz       .Lzero_return

    # Compute loop counts
    movq     %rdi, %rax          # n
    shrq     $2, %rax            # rax = n/4 (number of 4-element chunks)
    movq     %rax, %rcx
    shrq     $2, %rcx            # rcx = n/16 (outer loop iterations)
    andq     $3, %rax            # rax = remaining 4-element chunks (0-3)

    # Main vector loop: process 16 elements (4 YMM loads) per iteration
    testq    %rcx, %rcx
    jz       .Lchunks_remainder

.Lvector_loop_16:
    vmovupd  (%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm0, %ymm0

    vmovupd  32(%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm1, %ymm1

    vmovupd  64(%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm2, %ymm2

    vmovupd  96(%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm3, %ymm3

    addq     $128, %rsi          # advance by 16 doubles (128 bytes)
    decq     %rcx
    jnz      .Lvector_loop_16

# Process remaining 4-element chunks (0-3)
.Lchunks_remainder:
    testq    %rax, %rax
    jz       .Lremainder

    cmpq     $3, %rax
    je       .Lthree_chunks
    cmpq     $2, %rax
    je       .Ltwo_chunks

.Lone_chunk:
    vmovupd  (%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm0, %ymm0
    addq     $32, %rsi
    jmp      .Lremainder

.Ltwo_chunks:
    vmovupd  (%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm0, %ymm0
    addq     $32, %rsi
    vmovupd  (%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm1, %ymm1
    addq     $32, %rsi
    jmp      .Lremainder

.Lthree_chunks:
    vmovupd  (%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm0, %ymm0
    addq     $32, %rsi
    vmovupd  (%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm1, %ymm1
    addq     $32, %rsi
    vmovupd  (%rsi), %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm2, %ymm2
    addq     $32, %rsi

# Process final 0-3 elements (n % 4)
.Lremainder:
    movq     %rdi, %rcx
    andq     $3, %rcx            # rcx = n % 4
    jz       .Lhorizontal_sum

.Lscalar_loop:
    movsd    (%rsi), %xmm5
    mulsd    %xmm5, %xmm5
    addsd    %xmm5, %xmm4
    addq     $8, %rsi
    decq     %rcx
    jnz      .Lscalar_loop

# Horizontal reduction of vector accumulators
.Lhorizontal_sum:
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm3, %ymm2, %ymm2
    vaddpd   %ymm2, %ymm0, %ymm0

    # Sum the 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0  # low 64 bits = total sum

    # Add scalar remainder
    addsd    %xmm4, %xmm0

    # Square root
    sqrtsd   %xmm0, %xmm0
    ret

.Lzero_return:
    vxorpd   %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
