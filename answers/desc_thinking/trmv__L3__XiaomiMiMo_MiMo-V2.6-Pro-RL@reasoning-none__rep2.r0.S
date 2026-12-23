/* void trmv(long n, const double *L, const const double *x, double *y)
 * y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 * L stored row-major, lower-triangular (j <= i used).
 * System V: n in edi/rsi, L in rsi, x in rdx, y in rcx.
 */

    .text
    .globl trmv
    .type trmv, @function
trmv:
    /* Registers:
     * edi  -> n (long)
     * rsi  -> L (pointer)
     * rdx  -> x (pointer)
     * rcx  -> y (pointer)
     */

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movslq  %edi, %rdi          /* rdi = n (long) */

    /* Loop over i = 0 .. n-1 */
    xorl    %ebx, %ebx          /* rbx = i (row index) */

.Lloop_i:
    cmpq    %rdi, %rbx
    jge     .Ldone

    /* r12 = &L[i*n] = L + i*n*8 */
    movq    %rbx, %rax
    imulq   %rdi, %rax          /* rax = i*n */
    leaq    (%rsi, %rax, 8), %r12   /* r12 = L + (i*n)*8 */

    /* r13 = &y[i] */
    leaq    (%rcx, %rbx, 8), %r13   /* r13 = y + i*8 */

    /* length of this row's dot product: k = i+1 */
    leaq    1(%rbx), %r14       /* r14 = i+1 = number of terms */

    /* y[i] = 0 initially */
    xorpd   %xmm0, %xmm0        /* xmm0 = accumulator */

    /* Inner loop over j = 0 .. i */
    xorl    %r8d, %r8d          /* r8 = j */

.Lloop_j:
    cmpq    %r14, %r8
    jge     .Lrow_done

    /* Scalar fallback for the tail */
.Lscalar:
    /* Compute L[i*n+j] * x[j] */
    movq    (%r12, %r8, 8), %rax        /* rax = L[i*n+j] */
    movq    %rax, %xmm1                 /* xmm1 = L[i*n+j] */
    mulsd   (%rdx, %r8, 8), %xmm1       /* xmm1 *= x[j] */
    addsd   %xmm1, %xmm0                /* accumulate */

    incq    %r8
    jmp     .Lloop_j

.Lrow_done:
    /* Store y[i] */
    movsd   %xmm0, (%r13)

    incq    %rbx
    jmp     .Lloop_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
