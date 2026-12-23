/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * SysV AMD64:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key t:
 *   idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }
 *
 * Per key (n >= 1), branchless search:
 *   base = 0; len = n;
 *   while (len > 1) {
 *       half = len >> 1;
 *       if (sorted[base + half] < key) base += half;
 *       len -= half;
 *   }
 *   idx = base + (sorted[base] < key);
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    xorl    %r9d, %r9d              /* t = 0 */
    testq   %rdx, %rdx
    jle     4f                      /* q <= 0: nothing to do */

1:  /* outer loop over keys */
    movq    (%rcx,%r9,8), %r10      /* key = keys[t] */
    xorl    %eax, %eax              /* base = 0 */
    movq    %rdi, %r11              /* len = n */

2:  /* branchless halving loop */
    cmpq    $1, %r11
    jle     3f
    movq    %r11, %rbx
    shrq    $1, %rbx                /* half = len >> 1 */
    leaq    (%rax,%rbx), %r12       /* mid = base + half */
    movq    (%rsi,%r12,8), %r13     /* r13 = sorted[mid] */
    cmpq    %r10, %r13              /* flags from r13 - key */
    cmovlq  %r12, %rax              /* if sorted[mid] < key: base = mid */
    subq    %rbx, %r11              /* len -= half */
    jmp     2b

3:  /* final adjustment */
    movq    (%rsi,%rax,8), %r13     /* r13 = sorted[base] */
    xorl    %r12d, %r12d
    cmpq    %r10, %r13
    setl    %r12b                   /* r12 = (sorted[base] < key) */
    addq    %r12, %rax              /* result = base + that */
    movq    %rax, (%r8,%r9,8)       /* idx[t] = result */

    incq    %r9
    cmpq    %rdx, %r9
    jl      1b

4:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
