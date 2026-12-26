/* nrm2.S - Euclidean norm of a double vector using AVX */
/* double nrm2(long n, const double *x); */

#include <stddef.h>

.section .text
.align 16
.globl nrm2
.type nrm2, @function

nrm2:
    /* rdi = n, rsi = x */
    /* rax = n & -4 */
    mov     %rdi, %rax
    and     $-4, %rax               # round down to multiple of 4

    /* rcx = index i = 0 */
    xor     %rcx, %rcx

    /* ymm0 = 0.0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector loop: process 4 doubles per iteration */
    .p2align 4
.Lvec_loop:
    cmp     %rax, %rcx
    jge     .Lreduce

    vmovupd (%rsi,%rcx,8), %ymm1    # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1     # square
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %rcx
    jmp     .Lvec_loop

.Lreduce:
    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add: xmm0[0] += xmm0[1]

    /* Scalar tail loop */
    .p2align 4
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Lsqrt

    movsd   (%rsi,%rcx,8), %xmm1    # load x[i]
    mulsd   %xmm1, %xmm1            # square
    addsd   %xmm1, %xmm0            # accumulate
    inc     %rcx
    jmp     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt(sum)
    vzeroupper                      # clean upper YMM state
    ret

.size nrm2, .-nrm2
