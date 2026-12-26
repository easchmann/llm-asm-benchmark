#include <x86intrin.h>
#include <immintrin.h>

.text
.balign 16
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # return: xmm0 = double result

    testq %rdi, %rdi
    jle .Lreturn_zero

    # Initialize accumulators to zero
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    movq %rdi, %rcx         # rcx = n
    shrq $4, %rcx           # rcx = n / 16 (number of 16-element chunks)
    jz .Ltail_loop_entry    # if n < 16, skip main loop

    .balign 16
.Lmain_loop:
    # Load 16 doubles (4 ymm registers) from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Square
    vmulpd %ymm4, %ymm4, %ymm4
    vmulpd %ymm5, %ymm5, %ymm5
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7

    # Accumulate
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm7, %ymm3, %ymm3

    addq $128, %rsi         # advance pointer by 16 doubles (128 bytes)
    decq %rcx
    jnz .Lmain_loop

.Ltail_loop_entry:
    # Handle remaining elements (n % 16)
    andq $15, %rdi          # rdi = n % 16
    jz .Lhorizontal_sum

    .balign 16
.Ltail_loop:
    vmovsd (%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0  # accumulate into low element of ymm0
    addq $8, %rsi
    decq %rdi
    jnz .Ltail_loop

.Lhorizontal_sum:
    # Sum the 4 ymm accumulators (ymm0, ymm1, ymm2, ymm3)
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Horizontal sum within ymm0
    # ymm0 = [a7 a6 a5 a4 | a3 a2 a1 a0]
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits (a7..a4)
    vaddpd %xmm1, %xmm0, %xmm0        # xmm0 = [a3+a7 a2+a6 a1+a5 a0+a4]

    vperm2f128 $1, %ymm0, %ymm0, %ymm1 # Not needed, use shuffle
    # Better: haddpd twice
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [a2+a6+a1+a5  a3+a7+a0+a4 | ...]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [sum sum | ...]

    # sqrt
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
