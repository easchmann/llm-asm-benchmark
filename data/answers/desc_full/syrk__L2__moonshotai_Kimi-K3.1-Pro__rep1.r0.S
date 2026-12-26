    .text
    .globl syrk
    .type syrk, @function
syrk:
    /*
     * Arguments:
     *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
     *   rdx = C, rcx = A
     */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = m */
    movq    %rdx, %r14          /* r14 = C */
    movq    %rcx, %r15          /* r15 = A */

    xorl    %r8d, %r8d          /* r8 = i = 0 */
    movq    %r15, %r10          /* r10 = &A[0,0], later &A[i,0] */
    movq    %r14, %r11          /* r11 = &C[0,0], later &C[i,0] */

.Louter:
    xorl    %r9d, %r9d          /* r9 = j = 0 */
    movq    %r15, %rax          /* rax = &A[j,0], initially j = 0 */

.Linner:
    xorpd   %xmm2, %xmm2        /* sum = 0.0 */

    movq    %r13, %rdi          /* k = m */
    movq    %r10, %rsi          /* rsi = &A[i,0] */
    movq    %rax, %rdx          /* rdx = &A[j,0] */

.Ldot:
    movsd   (%rsi), %xmm3
    mulsd   (%rdx), %xmm3
    addsd   %xmm3, %xmm2        /* sum += A[i,k] * A[j,k] */

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ldot

    mulsd   %xmm0, %xmm2        /* sum = alpha * sum */
    movsd   (%r11,%r9,8), %xmm3
    mulsd   %xmm1, %xmm3        /* xmm3 = beta * C[i,j] */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r11,%r9,8)

    leaq    (%rax,%r13,8), %rax /* advance to &A[j+1,0] */
    incq    %r9
    cmpq    %r8, %r9
    jle     .Linner             /* continue while j <= i */

    leaq    (%r10,%r13,8), %r10 /* advance to &A[i+1,0] */
    leaq    (%r11,%r12,8), %r11 /* advance to &C[i+1,0] */
    incq    %r8
    cmpq    %r12, %r8
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
