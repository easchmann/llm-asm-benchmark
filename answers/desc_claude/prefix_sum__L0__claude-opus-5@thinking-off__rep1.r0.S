    .text
    .globl prefix_sum
    .type  prefix_sum, @function

/* void prefix_sum(long n, const long *a, long *out)
 *   rdi = n
 *   rsi = a
 *   rdx = out
 */
prefix_sum:
    xorl    %eax, %eax              /* s = 0 */
    movq    %rdi, %rcx              /* rcx = remaining count */
    testq   %rcx, %rcx
    jle     .Ldone

    /* ---- unrolled by 4 ---- */
    movq    %rcx, %r11
    andq    $-4, %r11               /* r11 = count rounded down to mult of 4 */
    jz      .Ltail

    xorl    %r10d, %r10d            /* index i = 0 */

    .p2align 4
.Lloop4:
    movq    (%rsi,%r10,8), %r8      /* a[i]   */
    movq    8(%rsi,%r10,8), %r9     /* a[i+1] */

    addq    %r8,  %rax              /* s += a[i]        -> out[i]   */
    movq    %rax, (%rdx,%r10,8)
    addq    %r9,  %rax              /* s += a[i+1]      -> out[i+1] */
    movq    %rax, 8(%rdx,%r10,8)

    movq    16(%rsi,%r10,8), %r8    /* a[i+2] */
    movq    24(%rsi,%r10,8), %r9    /* a[i+3] */

    addq    %r8,  %rax
    movq    %rax, 16(%rdx,%r10,8)
    addq    %r9,  %rax
    movq    %rax, 24(%rdx,%r10,8)

    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Lloop4

    /* advance pointers / counter past the unrolled part */
    leaq    (%rsi,%r11,8), %rsi
    leaq    (%rdx,%r11,8), %rdx
    subq    %r11, %rcx

.Ltail:
    testq   %rcx, %rcx
    jle     .Ldone

    .p2align 4
.Lloop1:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop1

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
