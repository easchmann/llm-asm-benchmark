        .text
        .globl syrk
        .type syrk, @function

syrk:
        /* Arguments (SysV ABI):
           rdi = n
           rsi = m
           xmm0 = alpha
           xmm1 = beta
           rdx = C
           rcx = A
        */

        push    %r12
        push    %r13
        push    %r14

        movq    %rdi, %r8      /* n */
        movq    %rsi, %r9      /* m */
        movq    %rdx, %r10     /* C */
        movq    %rcx, %r11     /* A */

        xorq    %r12, %r12     /* i = 0 */

outer_loop:
        cmpq    %r8, %r12
        jge     outer_done

        xorq    %r13, %r13     /* j = 0 */

inner_loop:
        cmpq    %r12, %r13
        jg      inner_done     /* if j > i, stop */

        /* row pointer for A[i*m] */
        movq    %r12, %rax
        imulq   %r9, %rax
        leaq    (%r11,%rax,8), %rdx

        /* row pointer for A[j*m] */
        movq    %r13, %rax
        imulq   %r9, %rax
        leaq    (%r11,%rax,8), %rcx

        xorq    %r14, %r14     /* k = 0 */
        xorpd   %xmm2, %xmm2   /* sum = 0 */

dot_loop:
        cmpq    %r9, %r14
        jge     dot_done

        movsd   (%rdx,%r14,8), %xmm3
        mulsd   (%rcx,%r14,8), %xmm3
        addsd   %xmm3, %xmm2

        incq    %r14
        jmp     dot_loop

dot_done:
        mulsd   %xmm0, %xmm2   /* alpha * sum */

        /* address of C[i*n + j] */
        movq    %r12, %rax
        imulq   %r8, %rax
        addq    %r13, %rax
        leaq    (%r10,%rax,8), %rax

        movsd   (%rax), %xmm4
        mulsd   %xmm1, %xmm4   /* beta * C[i][j] */
        addsd   %xmm4, %xmm2
        movsd   %xmm2, (%rax)

        incq    %r13
        jmp     inner_loop

inner_done:
        incq    %r12
        jmp     outer_loop

outer_done:
        pop     %r14
        pop     %r13
        pop     %r12
        ret

        .size syrk, .-syrk
