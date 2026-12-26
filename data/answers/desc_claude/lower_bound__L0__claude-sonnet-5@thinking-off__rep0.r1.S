    .text
    .globl lower_bound
    .type lower_bound,@function

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * Arguments (SysV AMD64):
 *   rdi = n
 *   rsi = sorted
 *   rdx = q
 *   rcx = keys
 *   r8  = idx
 */
lower_bound:
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jle     .Ldone          /* q <= 0: nothing to do (per spec q>=1, but be safe) */

    xorq    %r9, %r9        /* t = 0 */

.Lt_loop:
    xorq    %rax, %rax      /* lo = 0 */
    movq    %rdi, %r10      /* hi = n */
    movq    (%rcx,%r9,8), %r11   /* key = keys[t] */

.Lbsearch:
    cmpq    %r10, %rax
    jge     .Lstore         /* while (lo < hi) */

    movq    %r10, %r12      /* r12 = hi */
    subq    %rax, %r12      /* r12 = hi - lo */
    sarq    $1, %r12        /* r12 = (hi - lo) / 2  (arithmetic shift, nonneg so fine) */
    addq    %rax, %r12      /* r12 = mid = lo + (hi-lo)/2 */

    movq    (%rsi,%r12,8), %r13  /* sorted[mid] */
    cmpq    %r11, %r13
    jl      .Llo_update          /* sorted[mid] < key -> lo = mid + 1 */

    movq    %r12, %r10            /* else hi = mid */
    jmp     .Lbsearch

.Llo_update:
    leaq    1(%r12), %rax         /* lo = mid + 1 */
    jmp     .Lbsearch

.Lstore:
    movq    %rax, (%r8,%r9,8)     /* idx[t] = lo */

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lt_loop

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound
