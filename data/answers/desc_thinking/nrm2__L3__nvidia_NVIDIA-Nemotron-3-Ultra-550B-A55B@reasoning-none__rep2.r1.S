#include <immintrin.h>

.section .text
.balign 32
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # Returns double in xmm0

    testq %rdi, %rdi
    jle .L_return_zero

    vxorpd %ymm0, %ymm0, %ymm0          # ymm0 = sum0 (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1          # ymm1 = sum1
    vxorpd %ymm2, %ymm2, %ymm2          # ymm2 = sum2
    vxorpd %ymm3, %ymm3, %ymm3          # ymm3 = sum3

    movq %rdi, %rax
    shrq $4, %rax                       # number of 4-element vectors (16 doubles per iteration)
    testq %rax, %rax
    jz .L_tail_entry

    movq %rsi, %rcx                     # pointer
    leaq (%rcx,%rax,4), %rdx            # end of vectorized loop (address of x + 4*count)

.L_vec_loop:
    vmovupd (%rcx), %ymm4               # load 4 doubles
    vmulpd %ymm4, %ymm4, %ymm4          # square
    vaddpd %ymm4, %ymm0, %ymm0          # accumulate into sum0
    vmovupd 32(%rcx), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd 64(%rcx), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd 96(%rcx), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    addq $64, %rcx                      # 4 vectors * 16 bytes = 64 bytes = 16 doubles
    cmpq %rdx, %rcx
    jne .L_vec_loop

.L_tail_entry:
    # Horizontal reduction of 4 ymm accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Reduce ymm0 (4 doubles) to scalar
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0          # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0         # horizontal add within 128 bits

    # Process remaining elements (n % 16)
    andq $15, %rdi                      # remainder
    testq %rdi, %rdi
    jz .L_sqrt

    # rdi = remainder count (1-15)
    # rcx = current pointer (after vectorized loop)
.L_scalar_loop:
    vmovsd (%rcx), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rcx
    decq %rdi
    jnz .L_scalar_loop

.L_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.L_return_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
