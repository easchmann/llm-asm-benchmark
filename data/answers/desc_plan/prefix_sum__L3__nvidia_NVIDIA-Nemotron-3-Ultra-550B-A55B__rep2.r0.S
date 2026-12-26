/* prefix_sum.S - AVX2 implementation of inclusive prefix sum */
#include <sys/asm.h>

.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Prologue: save callee-saved register rbx */
    pushq   %rbx

    /* Initialize running sum to 0 */
    xorq    %rbx, %rbx

    /* Vector loop: process 4 elements per iteration (256-bit = 4×64-bit) */
    movq    %rdi, %rcx        /* rcx = n */
    shrq    $2, %rcx          /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .Lremainder       /* skip vector loop if n < 4 */

.Lvec:
    /* Load 4 elements from a */
    vmovdqu (%rsi), %ymm0

    /* Inclusive prefix sum within the 4-element chunk */
    vmovdqa %ymm0, %ymm1
    vpslldq $8, %ymm1, %ymm1          /* shift left by 8 bytes (1 element) */
    vpaddq  %ymm1, %ymm0, %ymm0

    vmovdqa %ymm0, %ymm1
    vpslldq $16, %ymm1, %ymm1         /* shift left by 16 bytes (2 elements) */
    vpaddq  %ymm1, %ymm0, %ymm0       /* ymm0 now holds [s0, s1, s2, s3] where s3 = chunk sum */

    /* Extract chunk sum (lane 3) */
    vextracti128 $1, %ymm0, %xmm1     /* high 128 bits (lanes 2,3) */
    vpextrq      $1, %xmm1, %rax      /* lane 3 -> rax */

    /* Add running sum (rbx) to all four lanes */
    vpbroadcastq %rbx, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0

    /* Store results to out */
    vmovdqu %ymm0, (%rdx)

    /* Update running sum and pointers */
    addq    %rax, %rbx
    addq    $32, %rsi
    addq    $32, %rdx

    decq    %rcx
    jnz     .Lvec

/* Remainder loop: handle 1, 2, or 3 remaining elements */
.Lremainder:
    movq    %rdi, %rcx
    andq    $3, %rcx                  /* rcx = n % 4 */
    testq   %rcx, %rcx
    jz      .Ldone

.Lrem:
    movq    (%rsi), %rax              /* load next element */
    addq    %rbx, %rax                /* add running sum */
    movq    %rax, (%rdx)              /* store prefix sum */
    movq    %rax, %rbx                /* update running sum */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lrem

.Ldone:
    /* Clean up AVX/SSE state */
    vzeroupper

    /* Epilogue: restore rbx and return */
    popq    %rbx
    ret

.size prefix_sum, .-prefix_sum
