/* nrm2.S - Euclidean norm of a double-precision vector
 *
 * double nrm2(long n, const double *x);
 *
 * Computes sqrt(sum(x[i] * x[i])) for i = 0 .. n-1.
 * Uses AVX 256-bit vectors (4 doubles per iteration) with a scalar cleanup.
 */
.text
.align 16
.globl nrm2
.type nrm2, @function

nrm2:
    /* System V AMD64 ABI:
     *   rdi = n (long)
     *   rsi = x (const double *)
     * Return value in xmm0 (double)
     */
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    vxorpd  %ymm0, %ymm0, %ymm0         # sum0
    vxorpd  %ymm1, %ymm1, %ymm1         # sum1
    vxorpd  %ymm2, %ymm2, %ymm2         # sum2
    vxorpd  %ymm3, %ymm3, %ymm3         # sum3

    movq    %rdi, %rcx                  # rcx = n
    shrq    $4, %rcx                    # rcx = n / 4 (iterations of 4 vectors = 16 elements)
    jz      .Lscalar_loop               # n < 16

    leaq    (%rsi,%rdi,8), %rdx         # rdx = end pointer (x + n)

.Lvec_loop:
    vmovupd (%rsi), %ymm4               # load 4 doubles
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4         # square
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0         # accumulate
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi                  # advance pointer by 16 doubles (4*4*8)
    decq    %rcx
    jnz     .Lvec_loop

    /* Horizontal sum of the four ymm accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lscalar_loop:
    cmpq    %rdx, %rsi
    jge     .Lhsum                      # rsi >= end -> done

    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0         # add to low element of ymm0
    addq    $8, %rsi
    jmp     .Lscalar_loop

.Lhsum:
    /* ymm0 holds four partial sums in its lanes.
     * Reduce to a single scalar in xmm0.
     */
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0         # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0         # pairwise add (a+b, c+d) -> (a+b, c+d)
    vhaddpd %xmm0, %xmm0, %xmm0         # (a+b+c+d, ...)

    vsqrtpd %xmm0, %xmm0                # square root
    vzeroupper
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
