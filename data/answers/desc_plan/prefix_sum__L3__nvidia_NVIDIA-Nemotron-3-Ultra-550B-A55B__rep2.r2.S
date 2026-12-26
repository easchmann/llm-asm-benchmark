/* prefix_sum.S - SSE2 implementation of inclusive prefix sum */

.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Prologue: save callee-saved register rbx */
    pushq   %rbx

    /* Initialize running sum to 0 */
    xorq    %rbx, %rbx

    /* Vector loop: process 2 elements per iteration (128-bit = 2×64-bit) */
    movq    %rdi, %rcx        /* rcx = n */
    shrq    $1, %rcx          /* rcx = n / 2 */
    testq   %rcx, %rcx
    jz      .Lremainder       /* skip vector loop if n < 2 */

.Lvec:
    /* Load 2 elements from a */
    movdqu  (%rsi), %xmm0

    /* Inclusive prefix sum within the 2-element chunk */
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1         /* shift left by 8 bytes (1 element) */
    paddq   %xmm1, %xmm0      /* xmm0 now holds [a0, a0+a1] */

    /* Extract chunk sum (lane 1, the high 64 bits) */
    movdqa  %xmm0, %xmm1
    psrldq  $8, %xmm1         /* shift right by 8 bytes to get high element */
    movq    %xmm1, %rax       /* chunk sum -> rax */

    /* Add running sum (rbx) to both lanes */
    movq    %rbx, %xmm1
    punpcklqdq %xmm1, %xmm1   /* duplicate rbx to both lanes */
    paddq   %xmm1, %xmm0

    /* Store results to out */
    movdqu  %xmm0, (%rdx)

    /* Update running sum and pointers */
    addq    %rax, %rbx
    addq    $16, %rsi
    addq    $16, %rdx

    decq    %rcx
    jnz     .Lvec

/* Remainder loop: handle 1 remaining element if n is odd */
.Lremainder:
    testq   $1, %rdi
    jz      .Ldone

    movq    (%rsi), %rax      /* load next element */
    addq    %rbx, %rax        /* add running sum */
    movq    %rax, (%rdx)      /* store prefix sum */
    /* No need to update rbx further */

.Ldone:
    /* Clean up AVX/SSE state */
    vzeroupper

    /* Epilogue: restore rbx and return */
    popq    %rbx
    ret

.size prefix_sum, .-prefix_sum
