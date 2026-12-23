/* lower_bound.S
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t in [0, q), idx[t] = smallest i in [0, n] such that
 * i == n or sorted[i] >= keys[t]. Branchy binary search per query.
 *
 * Arguments (System V): rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdx, %rdx
    jle     .Lexit              /* q <= 0: nothing to do */

    xor     %r9, %r9            /* t = 0 */

.Lquery:
    mov     (%rcx,%r9,8), %r11  /* key = keys[t] */
    xor     %eax, %eax          /* base = 0 */
    mov     %rdi, %rbx          /* len = n */

.Lsearch:
    test    %rbx, %rbx
    jz      .Lfound             /* len == 0 -> answer is base */

    mov     %rbx, %r12
    shr     $1, %r12            /* half = len / 2 */
    lea     (%rax,%r12), %r13   /* mid = base + half */
    mov     (%rsi,%r13,8), %r14 /* v = sorted[mid] */

    cmp     %r11, %r14          /* compare v with key */
    jge     .Lgo_left           /* v >= key: answer is at or before mid */

    /* v < key: answer lies in (mid, base + len) */
    lea     1(%r13), %rax       /* base = mid + 1 */
    sub     %r12, %rbx          /* len -= half */
    dec     %rbx                /* len -= 1  (len = len - half - 1) */
    jmp     .Lsearch

.Lgo_left:
    /* v >= key: answer lies in [base, mid) */
    mov     %r12, %rbx          /* len = half */
    jmp     .Lsearch

.Lfound:
    mov     %rax, (%r8,%r9,8)   /* idx[t] = base */
    inc     %r9
    cmp     %rdx, %r9
    jl      .Lquery

.Lexit:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
