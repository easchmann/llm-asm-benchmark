/* prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = a, rdx = out
 *
 *   long s = 0;
 *   for (long i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 */
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              /* s = 0 */
    xorl    %ecx, %ecx              /* i = 0 */

    movq    %rdi, %r8
    shrq    $2, %r8                 /* r8 = n / 4 */
    je      .Ltail_check

    .p2align 4
.Lloop4:                            /* unrolled by 4 */
    addq    0(%rsi,%rcx,8), %rax
    movq    %rax, 0(%rdx,%rcx,8)
    addq    8(%rsi,%rcx,8), %rax
    movq    %rax, 8(%rdx,%rcx,8)
    addq    16(%rsi,%rcx,8), %rax
    movq    %rax, 16(%rdx,%rcx,8)
    addq    24(%rsi,%rcx,8), %rax
    movq    %rax, 24(%rdx,%rcx,8)
    addq    $4, %rcx
    decq    %r8
    jne     .Lloop4

.Ltail_check:                       /* handle n % 4 remaining elements */
    cmpq    %rcx, %rdi
    je      .Ldone

    .p2align 4
.Ltail:
    addq    (%rsi,%rcx,8), %rax     /* s += a[i]   */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = s  */
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .Ltail

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
