/* x86-64 AT&T assembly implementation of double dot(long n, const double *x, const double *y) */
    .text
    .globl  dot
    .type   dot, @function

dot:
    /* System V AMD64: rdi = n, rsi = x, rdx = y.
       Return in xmm0. */

    /* If n < 4, fall back to scalar loop. */
    cmp     $4, %rdi
    jl      .Lscalar_all

    /* Initialize four vector accumulators to zero. */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Number of full 16-element blocks: n / 16 (unsigned division). */
    mov     %rdi, %rcx
    shr     $4, %rcx
    test    %rcx, %rcx
    jz      .Lskip_vector            /* no full block, go directly to remainder */

.Lvector_loop:
    /* Process 16 doubles per iteration, four accumulators (ymm0..ymm3). */
    vmovupd (%rsi),        %ymm4     /* x[i..i+3]   */
    vmovupd (%rdx),        %ymm5     /* y[i..i+3]   */
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm0, %ymm6, %ymm0

    vmovupd 32(%rsi),      %ymm4
    vmovupd 32(%rdx),      %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm1, %ymm6, %ymm1

    vmovupd 64(%rsi),      %ymm4
    vmovupd 64(%rdx),      %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm2, %ymm6, %ymm2

    vmovupd 96(%rsi),      %ymm4
    vmovupd 96(%rdx),      %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm3

    /* Advance pointers by 16 doubles (128 bytes). */
    add     $128, %rsi
    add     $128, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Lskip_vector:
    /* Combine the four accumulators into ymm0. */
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0

    /* Scalar accumulator for remainder (0 if remainder == 0). */
    vxorpd  %xmm4, %xmm4, %xmm4

    /* Remainder = n % 16. */
    mov     %rdi, %rax
    and     $15, %rax
    test    %rax, %rax
    jz      .Lreduce

.Lrem_loop:
    /* Handle remaining elements one by one. */
    vmovsd  (%rsi), %xmm5
    vmovsd  (%rdx), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm4
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Lrem_loop

.Lreduce:
    /* Horizontal reduction of ymm0 to a single double. */
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   /* swap 128-bit halves */
    vaddpd  %ymm0, %ymm1, %ymm0          /* add lanes pairwise: [s0+s2, s1+s3, ...] */
    vmovhlps %xmm0, %xmm0, %xmm1         /* extract second double of low 128-bit */
    vaddsd  %xmm0, %xmm1, %xmm0          /* final vector sum */

    /* Add scalar remainder sum. */
    vaddsd  %xmm4, %xmm0, %xmm0

    vzeroupper
    ret

.Lscalar_all:
    /* Simple scalar loop for n = 1, 2, 3. */
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdi, %rcx
    test    %rcx, %rcx
    jz      .Lscalar_done
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop
.Lscalar_done:
    vzeroupper
    ret

.size   dot, .-dot
