/* dot product: double dot(long n, const double *x, const double *y) */
.section .text
.globl dot
.type dot, @function

dot:
    /* Input: n in %rdi, x in %rsi, y in %rdx */
    /* Compute vector loop count (n/8) and remainder (n%8) */
    mov    %rdi, %rcx
    shr    $3, %rcx                /* %rcx = n / 8 */
    mov    %rdi, %r8
    and    $7, %r8                 /* %r8  = n % 8 */

    /* Zero two 256-bit accumulators */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    test   %rcx, %rcx
    jz     .Lhorizontal            /* Skip vector loop if n < 8 */

.Lvector_loop:
    /* First 4 doubles (32 bytes) */
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* Next 4 doubles */
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* Advance pointers by 64 bytes (8 doubles) */
    add     $64, %rsi
    add     $64, %rdx

    dec     %rcx
    jnz     .Lvector_loop

.Lhorizontal:
    /* Combine the two 256-bit accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Reduce 256-bit YMM0 to scalar in XMM0 */
    vextractf128 $1, %ymm0, %xmm1   /* High 128 bits -> XMM1 */
    vaddpd       %xmm1, %xmm0, %xmm0 /* Add low and high 128-bit halves */
    vhaddpd      %xmm0, %xmm0, %xmm0 /* Horizontal add: result in low 64 bits of XMM0 */

    /* Remainder loop (0-7 elements) */
    test   %r8, %r8
    jz     .Lreturn

.Lremainder_loop:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    add    $8, %rsi
    add    $8, %rdx
    dec    %r8
    jnz    .Lremainder_loop

.Lreturn:
    ret

.size dot, .-dot
