/* double nrm2(long n, const double *x)
 *
 * Computes the Euclidean norm ||x||_2 = sqrt(sum(x[i]^2)) for i=0..n-1.
 * Uses AVX (256-bit) for the main loop and SSE2 for the remainder.
 * System V AMD64 ABI: n in RDI, x in RSI, result in XMM0.
 */

.section .text
.align 16
.globl nrm2
.type nrm2, @function

nrm2:
    /* --- Register setup --- */
    mov     %rsi, %rax            /* RAX = current pointer into x */
    vxorpd  %ymm0, %ymm0, %ymm0   /* YMM0 = vector accumulator (4 doubles) */

    /* --- Vector loop: process 4 doubles per iteration --- */
    mov     %rdi, %rcx            /* RCX = n */
    shr     $2, %rcx              /* RCX = n / 4 (number of 256-bit chunks) */
    test    %rcx, %rcx
    je      1f                    /* Skip vector loop if n < 4 */

.align 16
2:  /* Vector loop body */
    vmovupd (%rax), %ymm1         /* Load 4 doubles (unaligned) */
    vmulpd  %ymm1, %ymm1, %ymm1   /* Square each element */
    vaddpd  %ymm1, %ymm0, %ymm0   /* Accumulate into YMM0 */
    add     $32, %rax             /* Advance pointer by 4*8 = 32 bytes */
    dec     %rcx
    jne     2b

    /* --- Horizontal reduction of YMM0 to a single double in XMM0 --- */
1:  vextractf128 $1, %ymm0, %xmm1     /* XMM1 = upper 128 bits of YMM0 (lanes 2,3) */
    vaddpd      %xmm1, %xmm0, %xmm0   /* XMM0 = [lane0+lane2, lane1+lane3] */
    vmovhlps    %xmm0, %xmm0, %xmm1   /* XMM1 = high 64 bits of XMM0 (lane1+lane3) */
    vaddsd      %xmm1, %xmm0, %xmm0   /* XMM0 = total sum of all 4 lanes */

    /* --- Remainder loop: handle n % 4 elements (0..3) --- */
    mov     %rdi, %rdx            /* RDX = n */
    and     $3, %rdx              /* RDX = n % 4 */
    test    %rdx, %rdx
    je      3f                    /* No remainder */

.align 4
4:  /* Remainder loop body */
    vmovsd  (%rax), %xmm1         /* Load next double */
    mulsd   %xmm1, %xmm1          /* Square */
    addsd   %xmm1, %xmm0          /* Accumulate into scalar sum in XMM0 */
    add     $8, %rax              /* Advance pointer by 8 bytes */
    dec     %rdx
    jne     4b

    /* --- Final square root --- */
3:  vsqrtsd %xmm0, %xmm0, %xmm0   /* XMM0 = sqrt(sum) */
    ret

.size nrm2, .-nrm2
