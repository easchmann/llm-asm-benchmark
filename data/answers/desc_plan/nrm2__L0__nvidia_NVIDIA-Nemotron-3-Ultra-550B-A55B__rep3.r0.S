/* double nrm2(long n, const double *x) */
/* Computes the Euclidean norm (2-norm) of vector x of length n. */
/* Uses AVX2 (256-bit) for 4 doubles per vector, processing 16 elements per iteration. */

.section .text
.global nrm2
.type nrm2, @function
.p2align 4

nrm2:
    /* Registers:
       RDI = n (input)
       RSI = x (input pointer)
       RCX = chunk loop counter (n/16)
       RDX = vector remainder counter ((n%16)/4)
       R8  = scalar remainder counter (n%4)
       RAX = temporary for remainder computation
       YMM0-YMM3 = vector accumulators (4 independent chains)
       YMM4 = temporary load/square register
       XMM5 = scalar accumulator for tail elements
       XMM0 = final result (return value)
    */

    /* Zero all accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorpd   %xmm5, %xmm5

    /* Compute chunk count: RCX = n / 16 */
    movq    %rdi, %rcx
    shrq    $4, %rcx              /* RCX = n >> 4 */
    testq   %rcx, %rcx
    jz      .L_vector_remainder   /* Skip chunk loop if n < 16 */

    .p2align 4
.L_chunk_loop:
    /* Load 4 contiguous vectors (16 doubles = 128 bytes) */
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rsi            /* Advance pointer by 16 doubles */
    decq    %rcx
    jnz     .L_chunk_loop

.L_vector_remainder:
    /* Compute vector remainder count: RDX = (n % 16) / 4 */
    movq    %rdi, %rax
    andq    $15, %rax             /* RAX = n % 16 */
    movq    %rax, %rdx
    shrq    $2, %rdx              /* RDX = (n%16) / 4 (0..3) */

    /* Compute scalar remainder count: R8 = n % 4 */
    andq    $3, %rax              /* RAX = n % 4 */
    movq    %rax, %r8

    /* Process up to 3 full vectors (4 doubles each) */
    /* First vector -> YMM0 */
    cmpq    $1, %rdx
    jl      .L_scalar_remainder
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi

    /* Second vector -> YMM1 */
    cmpq    $2, %rdx
    jl      .L_scalar_remainder
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $32, %rsi

    /* Third vector -> YMM2 */
    cmpq    $3, %rdx
    jl      .L_scalar_remainder
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $32, %rsi

.L_scalar_remainder:
    /* Process up to 3 scalar elements */
    /* First element */
    cmpq    $1, %r8
    jl      .L_reduce
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm5
    addq    $8, %rsi

    /* Second element */
    cmpq    $2, %r8
    jl      .L_reduce
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm5
    addq    $8, %rsi

    /* Third element */
    cmpq    $3, %r8
    jl      .L_reduce
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm5
    addq    $8, %rsi

.L_reduce:
    /* Horizontal reduction of the four YMM accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0   /* YMM0 += YMM1 */
    vaddpd  %ymm3, %ymm2, %ymm2   /* YMM2 += YMM3 */
    vaddpd  %ymm2, %ymm0, %ymm0   /* YMM0 += YMM2 (now holds 4 partial sums) */

    /* Reduce 4 doubles in YMM0 to a single double in XMM0 */
    vextractf128 $1, %ymm0, %xmm1  /* Extract high 128 bits */
    vaddpd       %xmm1, %xmm0, %xmm0  /* Add high to low (2 doubles left) */
    vunpckhpd    %xmm0, %xmm0, %xmm1  /* Duplicate high double */
    vaddsd       %xmm1, %xmm0, %xmm0  /* Add high to low -> scalar sum in XMM0 */

    /* Add scalar remainder */
    vaddsd  %xmm5, %xmm0, %xmm0

    /* Square root */
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret

.size nrm2, .-nrm2
