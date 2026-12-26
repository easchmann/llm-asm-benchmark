    .text
    .globl syrk
    .type syrk, @function

syrk:
    /* rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta */
    /* rdx = C, rcx = A */

    xorl    %eax, %eax              /* i = 0 */
    movq    %rcx, %r10              /* r10 = &A[i][0] */

.Louter_loop:
    cmpq    %rdi, %rax
    jge     .Ldone

    movq    %rcx, %r11              /* r11 = &A[j][0], initially j = 0 */
    xorl    %r8d, %r8d              /* j = 0 */

.Lcol_loop:
    xorpd   %xmm2, %xmm2            /* sum = 0.0 */
    xorl    %r9d, %r9d              /* k = 0 */

.Linner_loop:
    cmpq    %rsi, %r9
    jge     .Linner_done

    movsd   (%r10,%r9,8), %xmm3     /* A[i][k] */
    mulsd   (%r11,%r9,8), %xmm3     /* A[i][k] * A[j][k] */
    addsd   %xmm3, %xmm2            /* sum += ... */

    incq    %r9
    jmp     .Linner_loop

.Linner_done:
    mulsd   %xmm0, %xmm2            /* alpha * sum */
    movsd   (%rdx,%r8,8), %xmm3     /* C[i][j] */
    mulsd   %xmm1, %xmm3            /* beta * C[i][j] */
    addsd   %xmm3, %xmm2            /* beta*C[i][j] + alpha*sum */
    movsd   %xmm2, (%rdx,%r8,8)     /* store lower-triangular result */

    incq    %r8                     /* ++j */
    leaq    (%r11,%rsi,8), %r11     /* advance A[j] to the next row */

    cmpq    %rax, %r8
    jle     .Lcol_loop              /* continue while j <= i */

    incq    %rax                    /* ++i */
    leaq    (%rdx,%rdi,8), %rdx     /* advance C[i] to the next row */
    leaq    (%r10,%rsi,8), %r10     /* advance A[i] to the next row */

    jmp     .Louter_loop

.Ldone:
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
