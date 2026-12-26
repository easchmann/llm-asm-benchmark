.globl dot
.type dot, @function
dot:
    /* System V AMD64 ABI:
       rdi = n (long)
       rsi = x (const double*)
       rdx = y (const double*)
       Return double in xmm0.
    */

    /* Use AVX2 (YMM registers, 4 doubles each). */
    /* We'll accumulate in ymm0, ymm1, ymm2, ymm3 (16 elements per iteration). */
    /* Then handle remainder with 4-element chunks and scalar. */

    vxorpd  %ymm0, %ymm0, %ymm0   /* zero accumulators */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    mov     %rdi, %rax            /* rax = n */
    shr     $4, %rax              /* rax = n / 16 (number of 16-element iterations) */
    and     $15, %rdi             /* rdi = n % 16 (remaining elements) */

    test    %rax, %rax
    jz      .Lremainder_16        /* if n < 16, skip main vector loop */

.Lvector_loop_16:
    /* Load 4 doubles from x and y (32 bytes each) into ymm4, ymm5, multiply, accumulate. */
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add     $128, %rsi            /* advance pointers by 16 doubles = 128 bytes */
    add     $128, %rdx
    dec     %rax
    jnz     .Lvector_loop_16

.Lremainder_16:
    /* rdi = remaining elements (0-15). Process in chunks of 4 (one YMM load). */
    mov     %rdi, %rcx
    shr     $2, %rcx              /* rcx = number of 4-element chunks */
    and     $3, %rdi              /* rdi = remaining elements after 4-element chunks (0-3) */

    test    %rcx, %rcx
    jz      .Lreduce              /* no 4-element chunks */

.Lvector_loop_4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0   /* accumulate into ymm0 */

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop_4

.Lreduce:
    /* Horizontally sum ymm0, ymm1, ymm2, ymm3 into xmm0. */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0   /* ymm0 now holds 4 partial sums */

    /* Reduce ymm0 (4 doubles) to scalar in xmm0. */
    vextractf128 $1, %ymm0, %xmm1  /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0    /* xmm0 = low2 + high2 */
    vhaddpd %xmm0, %xmm0, %xmm0    /* xmm0[0] = sum of all 4 */

    /* Scalar loop for last 0-3 elements (rdi = 0..3). */
    test    %rdi, %rdi
    jz      .Lreturn

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper
    ret

.size dot, .-dot
