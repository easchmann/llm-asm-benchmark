/* call-id: 819543 */
    .text
    .globl lower_bound
    .type lower_bound,@function

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * rdi = n
 * rsi = sorted
 * rdx = q
 * rcx = keys
 * r8  = idx
 *
 * For each key in keys[0..q-1], do a binary search in sorted[0..n-1]
 * (which is non-decreasing) for the first element >= key, store its
 * index (or n if none) into idx[i].
 */

lower_bound:
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jle     .Ldone

    xorq    %r9, %r9          /* r9 = loop index i over keys */

.Lkey_loop:
    movq    (%rcx,%r9,8), %r10   /* r10 = key = keys[i] */

    xorq    %rax, %rax        /* lo = 0 */
    movq    %rdi, %r11        /* hi = n */

.Lbs_loop:
    cmpq    %r11, %rax
    jge     .Lbs_done
    /* mid = lo + (hi - lo) / 2 */
    movq    %r11, %r12
    subq    %rax, %r12
    sarq    $1, %r12
    addq    %rax, %r12        /* r12 = mid */

    movq    (%rsi,%r12,8), %r13   /* sorted[mid] */
    cmpq    %r10, %r13
    jl      .Lgo_right

    /* sorted[mid] >= key -> hi = mid */
    movq    %r12, %r11
    jmp     .Lbs_loop

.Lgo_right:
    /* sorted[mid] < key -> lo = mid + 1 */
    leaq    1(%r12), %rax
    jmp     .Lbs_loop

.Lbs_done:
    movq    %rax, (%r8,%r9,8)

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lkey_loop

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound
