/* prefix_sum.S - x86-64 AVX2 implementation of prefix_sum */

.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Arguments (System V AMD64 ABI):
     *   %rdi = n (long)
     *   %rsi = a (const long *)
     *   %rdx = out (long *)
     */

    /* Save pointers */
    movq    %rsi, %r8            /* r8 = current input pointer */
    movq    %rdx, %r9            /* r9 = current output pointer */

    /* Compute n_chunks = n / 4, remainder = n % 4 */
    movq    %rdi, %rax           /* rax = n */
    xorq    %rdx, %rdx           /* rdx = 0 (high half of dividend) */
    movq    $4, %rcx             /* rcx = divisor (4) */
    divq    %rcx                 /* rax = n/4, rdx = n%4 */
    movq    %rax, %rcx           /* rcx = loop counter (n_chunks) */
    movq    %rdx, %r10           /* r10 = remainder count */

    /* Initialize running sum = 0 */
    xorq    %r11, %r11           /* r11 = running sum of all previous elements */

    /* Vector loop: process 4 elements (32 bytes) per iteration */
    testq   %rcx, %rcx
    jz      1f                   /* skip vector loop if n_chunks == 0 */

vector_loop:
    /* Load 4 elements from a */
    vmovdqu (%r8), %ymm0

    /* Inclusive prefix sum within the 4 elements (AVX2, 4×64-bit) */
    vmovdqa %ymm0, %ymm1
    vpsrldq $8, %ymm1, %ymm1             /* shift right by 1 element per 128-bit lane */
    vpaddq  %ymm1, %ymm0, %ymm0          /* ymm0 = [a0, a0+a1, a2, a2+a3] */

    /* Propagate sum from low lane to high lane */
    vextracti128 $0, %ymm0, %xmm1        /* xmm1 = low 128 bits = [a0, a0+a1] */
    vpextrq  $1, %xmm1, %rax             /* rax = a0+a1 (high qword of low lane) */
    vmovq    %rax, %xmm2
    vpbroadcastq %xmm2, %xmm2            /* xmm2 = [a0+a1, a0+a1] */
    vpxor    %ymm2, %ymm2, %ymm2         /* zero ymm2 */
    vinserti128 $16, %xmm2, %ymm2, %ymm2 /* ymm2 = [0, 0, a0+a1, a0+a1] (imm8=0x10) */
    vpaddq   %ymm2, %ymm0, %ymm0         /* ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

    /* Add running sum to all four elements */
    vmovq    %r11, %xmm2
    vpbroadcastq %xmm2, %ymm2            /* ymm2 = [r11, r11, r11, r11] */
    vpaddq   %ymm2, %ymm0, %ymm0

    /* Store result to out */
    vmovdqu  %ymm0, (%r9)

    /* Update running sum to last element of this chunk */
    vextracti128 $1, %ymm0, %xmm1        /* xmm1 = high 128 bits = [sum2, sum3] */
    vpextrq  $1, %xmm1, %r11             /* r11 = sum3 = inclusive sum of chunk */

    /* Advance pointers by 32 bytes (4 elements) */
    addq     $32, %r8
    addq     $32, %r9

    /* Loop */
    decq     %rcx
    jnz      vector_loop

1:  /* Scalar cleanup for remainder elements (1-3) */
    testq    %r10, %r10
    jz       2f

scalar_loop:
    movq     (%r8), %rax
    addq     %rax, %r11
    movq     %r11, (%r9)
    addq     $8, %r8
    addq     $8, %r9
    decq     %r10
    jnz      scalar_loop

2:  /* Clean up upper YMM state for AVX/SSE transition */
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
