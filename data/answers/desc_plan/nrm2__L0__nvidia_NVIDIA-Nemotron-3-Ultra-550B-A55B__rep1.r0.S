/* x86-64 AVX2 implementation of nrm2 */
#include <linux/unistd.h>

.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    /* RDI = n (>=1), RSI = x */
    /* Return value in XMM0 */

    /* Vector loop: process 4 doubles per iteration */
    mov     %rdi, %rcx            /* rcx = n */
    shr     $2, %rcx              /* rcx = n / 4 */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 0 (accumulator) */

    test    %rcx, %rcx
    jz      2f                    /* skip vector loop if n < 4 */

1:  /* Vector loop */
    vmovupd (%rsi), %ymm1         /* load 4 doubles */
    vmulpd  %ymm1, %ymm1, %ymm1   /* square */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    add     $32, %rsi             /* advance pointer by 4*8 bytes */
    dec     %rcx
    jnz     1b

2:  /* Horizontal reduction: ymm0 (4 doubles) -> xmm0 (1 double) */
    vextractf128 $1, %ymm0, %xmm1 /* high 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0   /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0   /* pairwise add: (a+b, c+d) */
    vhaddpd %xmm0, %xmm0, %xmm0   /* final sum in low 64 bits */

    /* Scalar remainder loop: process n % 4 elements */
    mov     %rdi, %rdx            /* rdx = n */
    and     $3, %rdx              /* rdx = n & 3 */
    test    %rdx, %rdx
    jz      4f                    /* no remainder */

3:  /* Scalar loop */
    movsd   (%rsi), %xmm1         /* load double */
    mulsd   %xmm1, %xmm1          /* square */
    addsd   %xmm1, %xmm0          /* accumulate */
    add     $8, %rsi              /* advance pointer by 8 bytes */
    dec     %rdx
    jnz     3b

4:  /* Final square root */
    vsqrtsd %xmm0, %xmm0, %xmm0   /* sqrt(sum) */

    vzeroupper                    /* avoid AVX/SSE transition penalty */
    ret

.size nrm2, .-nrm2
