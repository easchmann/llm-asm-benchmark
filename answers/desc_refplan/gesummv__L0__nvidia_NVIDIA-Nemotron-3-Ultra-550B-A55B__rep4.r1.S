.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n
     *   xmm0 = alpha
     *   xmm1 = beta
     *   rsi = A
     *   rdx = B
     *   rcx = tmp
     *   r8  = x
     *   r9  = y
     */

    mov     %rdi, %rax          /* rax = n */
    and     $-4, %rax           /* rax = n & -4 (vector loop limit) */
    xor     %r10, %r10          /* r10 = i (row index) */

.outer_loop:
    cmp     %r10, %rdi
    jge     .done               /* if i >= n, exit */

    vxorpd  %ymm2, %ymm2, %ymm2 /* clear A accumulator */
    vxorpd  %ymm3, %ymm3, %ymm3 /* clear B accumulator */
    xor     %r11, %r11          /* r11 = j (column index) */

.vector_loop:
    cmp     %r11, %rax
    jge     .reduce             /* if j >= n&~3, go to reduction */

    /* Load 4 elements of x */
    vmovupd (%r8, %r11, 8), %ymm4

    /* A part */
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* B part */
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    add     $4, %r11
    jmp     .vector_loop

.reduce:
    /* Horizontal reduction of ymm2 (A sum) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4   /* xmm4 = high 128 bits (elements 2,3) */
    vaddpd     %xmm4, %xmm2, %xmm2  /* xmm2 = [sum0+sum2, sum1+sum3] */
    vhaddpd    %xmm2, %xmm2, %xmm2  /* xmm2 = [total_A, total_A] */

    /* Horizontal reduction of ymm3 (B sum) to scalar in xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd     %xmm4, %xmm3, %xmm3
    vhaddpd    %xmm3, %xmm3, %xmm3  /* xmm3 = [total_B, total_B] */

.scalar_loop:
    cmp     %r11, %rdi
    jge     .store_results          /* if j >= n, done with row */

    /* A scalar part */
    movsd   (%r8, %r11, 8), %xmm4
    mulsd   (%rsi, %r11, 8), %xmm4
    addsd   %xmm4, %xmm2

    /* B scalar part */
    movsd   (%r8, %r11, 8), %xmm4
    mulsd   (%rdx, %r11, 8), %xmm4
    addsd   %xmm4, %xmm3

    inc     %r11
    jmp     .scalar_loop

.store_results:
    /* tmp[i] = sum_A */
    movsd   %xmm2, (%rcx, %r10, 8)

    /* y[i] = alpha * sum_A + beta * sum_B */
    mulsd   %xmm0, %xmm2            /* xmm2 = alpha * sum_A */
    mulsd   %xmm1, %xmm3            /* xmm3 = beta * sum_B */
    addsd   %xmm3, %xmm2            /* xmm2 = alpha*sum_A + beta*sum_B */
    movsd   %xmm2, (%r9, %r10, 8)   /* y[i] = result */

    /* Advance row pointers by n * sizeof(double) */
    lea     (%rsi, %rdi, 8), %rsi
    lea     (%rdx, %rdi, 8), %rdx

    inc     %r10
    jmp     .outer_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
