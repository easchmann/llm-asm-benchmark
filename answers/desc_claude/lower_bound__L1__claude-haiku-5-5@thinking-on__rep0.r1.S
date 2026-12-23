/* lower_bound.S
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * For each query t in [0, q), idx[t] = smallest i in [0, n] such that
 * i == n or sorted[i] >= keys[t].
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Register use:
 *   rdi  n (unchanged)        rsi  sorted      rcx  keys
 *   r8   idx                  r12  t (query index)
 *   r13  q                    r14  key
 *   rbx  base                 rax  len
 *   r10  half                 r11  mid
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        mov     %rdx, %r13              /* r13 = q */
        xor     %r12d, %r12d            /* t = 0 */

.Lquery:
        cmp     %r13, %r12
        jae     .Ldone                  /* all queries processed */

        mov     (%rcx,%r12,8), %r14     /* r14 = keys[t] */
        xor     %ebx, %ebx              /* base = 0 */
        mov     %rdi, %rax              /* len = n */

        /* Invariant: answer lies in [base, base + len]. */
.Lsearch:
        test    %rax, %rax
        jz      .Lstore                 /* len == 0 -> answer is base */

        mov     %rax, %r10
        shr     $1, %r10                /* half = len / 2 */
        lea     (%rbx,%r10), %r11       /* mid = base + half */

        /* if sorted[mid] < key: answer > mid */
        cmp     %r14, (%rsi,%r11,8)     /* flags from sorted[mid] - key */
        jl      .Lgreater

        /* sorted[mid] >= key: answer in [base, mid] */
        mov     %r10, %rax              /* len = half */
        jmp     .Lsearch

.Lgreater:
        /* answer in [mid + 1, base + len] */
        lea     1(%r11), %rbx           /* base = mid + 1 */
        sub     %r10, %rax              /* len -= half */
        dec     %rax                    /* len = len - half - 1 */
        jmp     .Lsearch

.Lstore:
        mov     %rbx, (%r8,%r12,8)      /* idx[t] = base */
        inc     %r12
        jmp     .Lquery

.Ldone:
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
