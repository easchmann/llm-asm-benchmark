        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        /* rdi = n, rsi = L, rdx = x, rcx = y */
        movq    %rdi, %r10              /* row stride in bytes */
        shlq    $3, %r10
        xorl    %eax, %eax              /* i = 0 */
        movq    %rsi, %r8               /* r8 = &L[i][0] */

.Louter:
        cmpq    %rdi, %rax
        jge     .Ldone

        movq    %rax, %r11
        incq    %r11                    /* valid columns in row i: i + 1 */
        xorpd   %xmm0, %xmm0            /* sum = 0.0 */
        xorl    %r9d, %r9d              /* j = 0 */

.Linner:
        cmpq    %r11, %r9
        jge     .Lstore
        movsd   (%r8,%r9,8), %xmm1      /* L[i*n + j] */
        mulsd   (%rdx,%r9,8), %xmm1     /* * x[j] */
        addsd   %xmm1, %xmm0
        incq    %r9
        jmp     .Linner

.Lstore:
        movsd   %xmm0, (%rcx)           /* y[i] = sum */
        addq    $8, %rcx
        addq    %r10, %r8               /* next matrix row */
        incq    %rax
        jmp     .Louter

.Ldone:
        ret
        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
