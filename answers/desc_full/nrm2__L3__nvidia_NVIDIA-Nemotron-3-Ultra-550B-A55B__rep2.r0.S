.section .text
.globl nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# Computes the Euclidean norm (2-norm) of a double-precision vector.
# System V AMD64 ABI: n in RDI, x in RSI, returns double in XMM0.

nrm2:
    mov     %rdi, %rcx                # copy n to RCX for loop counter
    test    %rcx, %rcx
    jz      .Lreturn_zero             # handle n == 0 (though n >= 1 per spec)

    # Initialize four YMM accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

# Main loop: process 16 elements (4 YMM loads) per iteration
.Lloop16:
    cmp     $16, %rcx
    jl      .Lloop4

    vmovupd (%rsi), %ymm4             # load 4 doubles
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4       # square
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0       # accumulate
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $128, %rsi                # advance pointer by 16*8 bytes
    sub     $16, %rcx
    jmp     .Lloop16

# Loop for remaining chunks of 4 elements
.Lloop4:
    cmp     $4, %rcx
    jl      .Lscalar

    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lloop4

# Scalar loop for 1-3 remaining elements
.Lscalar:
    test    %rcx, %rcx
    jz      .Lreduce

.Lscalar_loop:
    vmovsd  (%rsi), %xmm4             # load one double
    vmulsd  %xmm4, %xmm4, %xmm4       # square
    vaddsd  %xmm4, %xmm0, %xmm0       # add to low element of ymm0
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_loop

# Horizontal reduction of the four YMM accumulators
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Sum the 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add high to low -> 2 doubles
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add -> [sum, sum]

    vsqrtsd %xmm0, %xmm0, %xmm0       # square root
    vzeroupper                        # avoid AVX-SSE transition penalty
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
