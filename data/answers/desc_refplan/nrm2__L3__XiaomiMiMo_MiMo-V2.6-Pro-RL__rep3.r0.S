/* nrm2: Euclidean norm (length) of a double vector, n >= 1.
 * double nrm2(long n, const double *x);
 * System V AMD64: n -> rdi, x -> rsi, result -> xmm0.
 * Uses AVX (256-bit) for the bulk, scalar tail with SSE/AVX scalar ops.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    /* ymm0 = accumulator of partial sums of squares */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* rax = n & -4  (number of elements processed in the vector loop) */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* i = 0 */
    xorl    %ecx, %ecx

    /* ---- vector loop: 4 elements per iteration -------------------------------- */
    .p2align 4
.Lvec:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1          /* ymm1 = x[i..i+3]           */
    vmulpd  %ymm1, %ymm1, %ymm1           /* ymm1 = squares             */
    vaddpd  %ymm1, %ymm0, %ymm0           /* accumulate                 */
    addq    $4, %rcx
    jmp     .Lvec

    /* ---- reduce 4 lanes of ymm0 into the low lane of xmm0 -------------------- */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1         /* xmm1 = lanes 2,3           */
    vaddpd  %xmm1, %xmm0, %xmm0           /* [l0+l2, l1+l3]             */
    vhaddpd %xmm0, %xmm0, %xmm0           /* low lane = full sum        */

    /* ---- scalar loop: remaining i = [n & -3 ... n) --------------------------- */
    .p2align 4
.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1          /* xmm1 = x[i]                */
    vmulsd  %xmm1, %xmm1, %xmm1           /* square                     */
    vaddsd  %xmm1, %xmm0, %xmm0           /* accumulate                 */
    addq    $1, %rcx
    jmp     .Lscalar

    /* ---- sqrt(sum) and return ----------------------------------------------- */
.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
