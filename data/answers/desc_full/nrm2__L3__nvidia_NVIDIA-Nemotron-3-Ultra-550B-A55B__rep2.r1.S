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

# Main vector loop: process 16 elements (4 YMM loads) per iteration
.Lvector_loop:
    cmp     $16, %rcx
    jl      .Lscalar_loop

    vmovupd (%rsi), %ymm4             # load 4 doubles (elements 0-3)
    vmovupd 32(%rsi), %ymm5           # elements 4-7
    vmovupd 64(%rsi), %ymm6           # elements 8-11
    vmovupd 96(%rsi), %ymm7           # elements 12-15

    vmulpd  %ymm4, %ymm4, %ymm4       # square
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0       # accumulate into ymm0
    vaddpd  %ymm5, %ymm1, %ymm1       # accumulate into ymm1
    vaddpd  %ymm6, %ymm2, %ymm2       # accumulate into ymm2
    vaddpd  %ymm7, %ymm3, %ymm3       # accumulate into ymm3

    add     $128, %rsi                # advance pointer by 16*8 bytes
    sub     $16, %rcx
    jmp     .Lvector_loop

# Scalar loop for remaining 0-15 elements
.Lscalar_loop:
    vxorpd  %xmm4, %xmm4, %xmm4       # scalar accumulator for remainder
    test    %rcx, %rcx
    jz      .Lreduce

.Lscalar_loop_body:
    vmovsd  (%rsi), %xmm5             # load one double
    vmulsd  %xmm5, %xmm5, %xmm5       # square
    vaddsd  %xmm5, %xmm4, %xmm4       # accumulate in scalar register
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_loop_body

# Horizontal reduction of the four YMM accumulators
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0       # sum ymm1 into ymm0
    vaddpd  %ymm2, %ymm0, %ymm0       # sum ymm2 into ymm0
    vaddpd  %ymm3, %ymm0, %ymm0       # sum ymm3 into ymm0

    # Sum the 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits (lanes 2-3)
    vaddpd  %xmm1, %xmm0, %xmm0       # add high to low -> 2 doubles in xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add -> [sum, sum] in xmm0

    # Add scalar remainder
    vaddsd  %xmm4, %xmm0, %xmm0       # add remainder sum to total

    vsqrtsd %xmm0, %xmm0, %xmm0       # square root of low double
    vzeroupper                        # avoid AVX-SSE transition penalty
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
