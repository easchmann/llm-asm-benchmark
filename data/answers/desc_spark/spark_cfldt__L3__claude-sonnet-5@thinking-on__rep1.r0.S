        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function

spark_cfldt:
        /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */

        movsd   %xmm0, %xmm8      /* save dx  */
        movsd   %xmm1, %xmm9      /* save cfl */
        pxor    %xmm10, %xmm10    /* max_rate = 0.0 */

        xorq    %rcx, %rcx        /* i = 0 */

.Lloop:
        cmpq    %rdi, %rcx
        jge     .Ldone

        imulq   $56, %rcx, %rax   /* offset = i*7*8 */

        movsd   (%rsi,%rax), %xmm1     /* density  */
        movsd   8(%rsi,%rax), %xmm2    /* vx       */
        movsd   32(%rsi,%rax), %xmm3   /* pressure */
        movsd   40(%rsi,%rax), %xmm4   /* gamma    */

        mulsd   %xmm3, %xmm4      /* gamma*pressure */
        divsd   %xmm1, %xmm4      /* /density */
        sqrtsd  %xmm4, %xmm4      /* sound speed */

        andpd   abs_mask(%rip), %xmm2  /* |vx| */
        addsd   %xmm4, %xmm2      /* |vx| + cs */
        divsd   %xmm8, %xmm2      /* (|vx|+cs)/dx */

        maxsd   %xmm2, %xmm10     /* max_rate = max(max_rate, rate) */

        incq    %rcx
        jmp     .Lloop

.Ldone:
        pxor    %xmm0, %xmm0
        ucomisd %xmm0, %xmm10
        je      .Lzero

        divsd   %xmm10, %xmm9
        movapd  %xmm9, %xmm0
        ret

.Lzero:
        movq    $0x7FEFFFFFFFFFFFFF, %rax
        movq    %rax, %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .align 16
abs_mask:
        .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
