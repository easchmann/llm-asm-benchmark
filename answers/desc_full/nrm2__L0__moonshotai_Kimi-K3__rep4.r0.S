/*
 * double nrm2(long n, const double *x)
 *
 * System V ABI:
 *   %rdi = n (long)
 *   %rsi = x (const double *)
 *   return value in %xmm0
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i] * x[i]).
 * Vectorized with AVX (4 doubles/vector, two accumulators),
 * scalar tail loop, sqrt done with the sqrtsd instruction.
 */
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 0 = 0.0
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 1 = 0.0
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rdx
    andq    $-8, %rdx               # rdx = n & ~7L (end of vector part)

    cmpq    %rdx, %rax
    jge     .Lvec_done

.Lvec_loop:                         # process 8 elements per iteration
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2     # squares
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    cmpq    %rdx, %rax
    jl      .Lvec_loop

.Lvec_done:                         # horizontal reduction of the two ymm accs
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # two partial sums left in xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # scalar sum in xmm0[63:0]

    cmpq    %rdi, %rax              # any tail elements left?
    jge     .Lsqrt

.Ltail_loop:                        # scalar loop for the remaining n % 8
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # return sqrt(s)
    vzeroupper                      # avoid AVX->SSE transition penalties
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
