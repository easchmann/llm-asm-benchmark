/* prefix_sum: void prefix_sum(long n, const long *a, long *out) */
    .text
    .globl prefix_sum

/* Constant mask to zero out the lower two 64-bit lanes of a YMM register */
    .section .rodata
    .align 32
.L_mask_low_zero:
    .quad 0, 0, 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF

    .text
prefix_sum:
    /* System V x86-64: rdi = n, rsi = a, rdx = out */
    xor  %eax, %eax              /* total = 0 */

    /* compute block count = n / 4 and remainder = n % 4 */
    mov  %rdi, %r8
    shr  $2, %r8                 /* r8 = n / 4 (4 64-bit integers per YMM) */
    mov  %rdi, %r9
    and  $3, %r9                 /* r9 = n % 4 */

    test %r8, %r8
    jz   .L_tail                 /* if no full blocks, go to tail */

.L_loop4:
    /* load 4 longs */
    vmovdqu (%rsi), %ymm0

    /* compute prefix sums within each 128-bit lane:
       ymm0 = [a0, a1, a2, a3]
       intra-lane shift: [0, a0, 0, a2] */
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0   /* ymm0 = [a0, a0+a1, a2, a2+a3] */

    /* broadcast the sum of the lower lane (a0+a1) to all lanes */
    vpermq  $0x55, %ymm0, %ymm1   /* ymm1 = [a0+a1, a0+a1, a0+a1, a0+a1] */
    /* zero out the lower two lanes, giving [0,0, a0+a1, a0+a1] */
    vpand   .L_mask_low_zero(%rip), %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0   /* ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

    /* add current running total to all four elements */
    vpbroadcastq %rax, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0

    /* store result */
    vmovdqu %ymm0, (%rdx)

    /* update total = value of the highest element (total + sum of block) */
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rcx
    mov %rcx, %rax

    /* advance pointers: 4 longs = 32 bytes */
    add $32, %rsi
    add $32, %rdx
    dec %r8
    jnz .L_loop4

.L_tail:
    /* scalar loop for remaining n % 4 elements */
    test %r9, %r9
    jz  .L_done
.L_tail_loop:
    mov (%rsi), %rcx
    add %rcx, %rax                /* total += a[i] */
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %r9
    jnz .L_tail_loop

.L_done:
    vzeroupper                    /* clear upper halves of YMM registers */
    ret

    .size prefix_sum, .-prefix_sum
