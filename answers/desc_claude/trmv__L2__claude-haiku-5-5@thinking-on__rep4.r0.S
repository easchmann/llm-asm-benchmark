/* y = L x, L lower-triangular n x n (row-major), SSE2, System V AMD64 ABI.
 *   rdi = n, rsi = L, rdx = x, rcx = y
 * Row i computes y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]; entries above the diagonal are never read. */

    .text
    .globl trmv
    .type trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %r8d, %r8d              /* i = 0                          */
    movq    %rsi, %r10              /* r10 = pointer to row i of L    */

.Lrow:
    pxor    %xmm0, %xmm0            /* accumulator A                  */
    pxor    %xmm1, %xmm1            /* accumulator B                  */
    leaq    1(%r8), %r11            /* r11 = count = i + 1            */
    xorl    %eax, %eax              /* j = 0                          */

    /* 4 products per iteration */
.Lvec4:
    leaq    4(%rax), %r9
    cmpq    %r11, %r9
    ja      .Lvec2
    movupd  (%r10,%rax,8), %xmm2
    movupd  16(%r10,%rax,8), %xmm3
    movupd  (%rdx,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm4, %xmm2
    mulpd   %xmm5, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    movq    %r9, %rax
    jmp     .Lvec4

    /* 2 products */
.Lvec2:
    leaq    2(%rax), %r9
    cmpq    %r11, %r9
    ja      .Ltail
    movupd  (%r10,%rax,8), %xmm2
    movupd  (%rdx,%rax,8), %xmm4
    mulpd   %xmm4, %xmm2
    addpd   %xmm2, %xmm0
    movq    %r9, %rax

    /* scalar remainder */
.Ltail:
    cmpq    %r11, %rax
    jae     .Lreduce
    movsd   (%r10,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    jmp     .Ltail

    /* horizontal sum and store y[i] */
.Lreduce:
    addpd   %xmm1, %xmm0            /* xmm0 = {a0+b0, a1+b1}          */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           /* xmm1 low = high lane of xmm0   */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%r8,8)

    /* advance to next row */
    incq    %r8
    leaq    (%r10,%rdi,8), %r10
    cmpq    %rdi, %r8
    jb      .Lrow

.Ldone:
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
