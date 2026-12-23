    .text
    .globl  lower_bound
    .type   lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */

lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jle     .Ldone                  /* q <= 0: nothing to do */

    movq    %rdi, %rbp              /* rbp = n */
    xorq    %rax, %rax
    testq   %rbp, %rbp
    cmovle  %rax, %rbp              /* rbp = max(n, 0) */

    xorq    %r9, %r9                /* r9 = query index */

    .align  16
.Lquery:
    movq    (%rcx,%r9,8), %r10      /* r10 = key */
    xorq    %rax, %rax              /* rax = lo  = 0 */
    movq    %rbp, %r11              /* r11 = len = n */

    testq   %r11, %r11
    jz      .Lstore

    /* Branchless binary search:
         half  = len >> 1
         probe = lo + half
         if (sorted[probe] < key) { lo = probe + 1; len = len - half - 1; }
         else                     { len = half; }
       Terminates because len strictly decreases while len > 0. */
    .align  16
.Lbs:
    movq    %r11, %rbx
    shrq    $1, %rbx                /* rbx = half */
    leaq    (%rax,%rbx), %r12       /* r12 = probe */
    movq    %r11, %r13
    subq    %rbx, %r13
    decq    %r13                    /* r13 = len - half - 1 */
    leaq    1(%r12), %rdi           /* rdi = probe + 1 */
    cmpq    %r10, (%rsi,%r12,8)     /* sorted[probe] vs key */
    cmovl   %rdi, %rax              /* if less: lo = probe + 1 */
    cmovge  %rbx, %r13              /* else:    len = half     */
    movq    %r13, %r11
    testq   %r11, %r11
    jnz     .Lbs

.Lstore:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lquery

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
