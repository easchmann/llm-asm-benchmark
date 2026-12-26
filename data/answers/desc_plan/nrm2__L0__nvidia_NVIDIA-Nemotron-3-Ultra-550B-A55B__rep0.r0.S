.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # Zero the AVX accumulator (4 partial sums)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles per iteration while n >= 4
    cmp     $4, %rdi
    jl      .Lscalar

.Lvector:
    vmovupd (%rsi), %ymm1          # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1    # square each element
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    add     $32, %rsi              # advance pointer by 4*8 bytes
    sub     $4, %rdi               # decrement element count
    cmp     $4, %rdi
    jge     .Lvector

# Horizontal reduction of the 4 partial sums in ymm0
.Lscalar:
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits (sum2, sum3)
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [sum0+sum2, sum1+sum3]
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[63:0] = sum0+sum1+sum2+sum3

    # Scalar remainder loop (0–3 elements)
    test    %rdi, %rdi
    jz      .Lsqrt
.Lscalar_loop:
    movsd   (%rsi), %xmm1          # load one double
    mulsd   %xmm1, %xmm1           # square
    addsd   %xmm1, %xmm0           # add to scalar accumulator
    add     $8, %rsi
    dec     %rdi
    jnz     .Lscalar_loop

# Final square root
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
