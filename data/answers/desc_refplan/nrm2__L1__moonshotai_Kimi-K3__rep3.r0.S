/* double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i]).
 *
 * System V AMD64 ABI:
 *   n    -> rdi
 *   x    -> rsi
 *   ret  -> xmm0 (low lane)
 *
 * Uses only caller-saved registers; no stack frame.
 * AVX (256-bit) main loop, SSE2/AVX scalar tail.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     # s = 0 in all four lanes
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4: end index of vector part
    xorl    %ecx, %ecx              # i = 0

    /* Vector loop: accumulate squares of x[i..i+3], 4 at a time */
.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3] (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1     # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    jmp     .Lvec_loop

    /* Horizontal reduction: sum the 4 lanes into the low lane of xmm0 */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high two lanes
    vaddpd  %xmm1, %xmm0, %xmm0     # fold high half onto low half
    vunpckhpd %xmm0, %xmm0, %xmm1   # bring lane 1 into lane 0 of xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # total in low lane of xmm0

    /* Scalar loop: handle remaining n mod 4 elements (or all of them if n < 4) */
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1     # square
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    incq    %rcx
    jmp     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # result = sqrt(s)
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
