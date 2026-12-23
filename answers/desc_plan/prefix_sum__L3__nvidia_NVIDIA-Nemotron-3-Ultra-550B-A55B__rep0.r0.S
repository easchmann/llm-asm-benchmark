/* prefix_sum.S - AVX2 implementation of inclusive prefix sum */
#include <sys/asm.h>

.text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    /* Arguments:
     *   RDI = n (number of elements)
     *   RSI = a (input array)
     *   RDX = out (output array)
     */

    /* Compute vector loop count (n/4) and remainder (n%4) */
    mov     %rdi, %rax
    shr     $2, %rax
    mov     %rax, %r9          /* R9 = n_vec */
    mov     %rdi, %r10
    and     $3, %r10           /* R10 = n_rem */

    /* Initialize running sum to 0 */
    xor     %r8, %r8

    /* Vector loop: process 4 elements per iteration */
    .Lvector_loop:
    test    %r9, %r9
    jz      .Lscalar_loop

    /* Load 4 elements (32 bytes) from input */
    vmovdqu (%rsi), %ymm0

    /* Split YMM0 into two XMM halves: low (elements 0,1) in XMM0, high (2,3) in XMM1 */
    vextracti128 $1, %ymm0, %xmm1   /* XMM1 = high half */

    /* Inclusive scan on low half (XMM0) */
    vmovdqa  %xmm0, %xmm2
    vpslldq  $8, %xmm2              /* shift left by 8 bytes: (0, a0) */
    vpaddq   %xmm2, %xmm0, %xmm0    /* XMM0 = (a0, a0+a1) */

    /* Inclusive scan on high half (XMM1) */
    vmovdqa  %xmm1, %xmm2
    vpslldq  $8, %xmm2              /* shift left by 8 bytes: (0, a2) */
    vpaddq   %xmm2, %xmm1, %xmm1    /* XMM1 = (a2, a2+a3) */

    /* Propagate low half sum (a0+a1) to high half */
    vpextrq  $1, %xmm0, %rax        /* extract high 64 bits of XMM0 (a0+a1) */
    vpbroadcastq %rax, %xmm2        /* XMM2 = (a0+a1, a0+a1) */
    vpaddq   %xmm2, %xmm1, %xmm1    /* XMM1 = (a2+a0+a1, a2+a3+a0+a1) */

    /* Merge halves back into YMM0 */
    vinserti128 $0, %xmm0, %ymm0, %ymm0  /* low half */
    vinserti128 $1, %xmm1, %ymm0, %ymm0  /* high half */

    /* Add running sum to all four elements */
    vpbroadcastq %r8, %ymm1
    vpaddq   %ymm1, %ymm0, %ymm0

    /* Store result to output */
    vmovdqu %ymm0, (%rdx)

    /* Update running sum with last element of this chunk (element 3) */
    vextracti128 $1, %ymm0, %xmm1   /* get high half (elements 2,3) */
    vpextrq  $1, %xmm1, %r8         /* extract element 3 */

    /* Advance pointers and decrement counter */
    add     $32, %rsi
    add     $32, %rdx
    dec     %r9
    jnz     .Lvector_loop

    /* Scalar loop: handle remainder elements (1-3) */
    .Lscalar_loop:
    test    %r10, %r10
    jz      .Ldone

    mov     (%rsi), %rax
    add     %rax, %r8
    mov     %r8, (%rdx)

    add     $8, %rsi
    add     $8, %rdx
    dec     %r10
    jnz     .Lscalar_loop

    .Ldone:
    ret

.size prefix_sum, .-prefix_sum
