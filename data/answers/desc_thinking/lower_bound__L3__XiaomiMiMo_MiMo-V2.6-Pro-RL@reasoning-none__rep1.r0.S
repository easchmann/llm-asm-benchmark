    .text
    .globl lower_bound
    .type lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * SysV args:
 *      n      -> %rdi
 *      sorted -> %rsi
 *      q      -> %rdx
 *      keys   -> %rcx
 *      idx    -> %r8
 *
 * Algorithm: binary search on `sorted` for each key.
 * Because every level of a binary search contains a dependent cache miss,
 * two independent searches (two adjacent keys) are interleaved so that the
 * memory latency of one chain is hidden behind the other.  The remaining
 * (odd) key, if any, is processed by a plain scalar search.
 *
 * Register usage in the loops:
 *      %r12 = n          %r13 = sorted       %r14 = q
 *      %r15 = keys       %rbx  = idx         %rbp = i
 *      search A: %rax = lo1, %rsi = hi1, %rdx = key1 (mid1 in %rcx)
 *      search B: %r8  = lo2, %r10 = hi2, %r11 = key2 (mid2 in %rdi)
 *      %r9 = loaded element
 */

lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12                  /* n      */
    movq    %rsi, %r13                  /* sorted */
    movq    %rdx, %r14                  /* q      */
    movq    %rcx, %r15                  /* keys   */
    movq    %r8,  %rbx                  /* idx    */

    xorq    %rbp, %rbp                  /* i = 0 */

/* ------------------------------------------------------------------
 *  Process keys two at a time while at least two keys remain.
 * ------------------------------------------------------------------ */
.Lpair_loop:
    movq    %r14, %rax
    subq    %rbp, %rax
    cmpq    $2, %rax
    jb      .Ltail_loop                 /* fewer than 2 keys left */

    movq    (%r15,%rbp,8),   %rdx       /* key1 */
    movq    8(%r15,%rbp,8),  %r11       /* key2 */

    xorq    %rax, %rax                  /* lo1 = 0 */
    movq    %r12, %rsi                  /* hi1 = n */
    xorq    %r8,  %r8                   /* lo2 = 0 */
    movq    %r12, %r10                  /* hi2 = n */

.Lpair_bs:

    /* ---------- search A : advance one level if lo1 < hi1 ---------- */
    cmpq    %rsi, %rax
    jge     .La_done
        movq    %rsi, %rcx
        subq    %rax, %rcx
        shrq    $1, %rcx
        addq    %rax, %rcx              /* mid1 = lo1 + (hi1-lo1)/2 */
        movq    (%r13,%rcx,8), %r9      /* sorted[mid1] */
        cmpq    %rdx, %r9
        jge     .La_hi
            leaq    1(%rcx), %rax        /* lo1 = mid1 + 1 */
            jmp     .La_done
.La_hi:
        movq    %rcx, %rsi               /* hi1 = mid1 */
.La_done:

    /* ---------- search B : advance one level if lo2 < hi2 ---------- */
    cmpq    %r10, %r8
    jge     .Lb_done
        movq    %r10, %rdi
        subq    %r8,  %rdi
        shrq    $1, %rdi
        addq    %r8,  %rdi              /* mid2 = lo2 + (hi2-lo2)/2 */
        movq    (%r13,%rdi,8), %r9      /* sorted[mid2] */
        cmpq    %r11, %r9
        jge     .Lb_hi
            leaq    1(%rdi), %r8         /* lo2 = mid2 + 1 */
            jmp     .Lb_done
.Lb_hi:
        movq    %rdi, %r10               /* hi2 = mid2 */
.Lb_done:

    cmpq    %rsi, %rax
    jl      .Lpair_bs
    cmpq    %r10, %r8
    jl      .Lpair_bs

    movq    %rax, (%rbx,%rbp,8)        /* idx[i]   = lo1 */
    movq    %r8, 8(%rbx,%rbp,8)        /* idx[i+1] = lo2 */

    addq    $2, %rbp
    jmp     .Lpair_loop

/* ------------------------------------------------------------------
 *  Scalar tail: one remaining key
 * ------------------------------------------------------------------ */
.Ltail_loop:
    cmpq    %r14, %rbp
    jge     .Lend

    movq    (%r15,%rbp,8), %rdx         /* key */
    xorq    %rax, %rax                  /* lo = 0 */
    movq    %r12, %rsi                  /* hi = n */

.Lbs:
    cmpq    %rsi, %rax
    jge     .Lbs_done
        movq    %rsi, %rcx
        subq    %rax, %rcx
        shrq    $1, %rcx
        addq    %rax, %rcx              /* mid = lo + (hi-lo)/2 */
        movq    (%r13,%rcx,8), %r9      /* sorted[mid] */
        cmpq    %rdx, %r9
        jge     .Lbs_hi
            leaq    1(%rcx), %rax        /* lo = mid + 1 */
            jmp     .Lbs
.Lbs_hi:
        movq    %rcx, %rsi               /* hi = mid */
        jmp     .Lbs
.Lbs_done:

    movq    %rax, (%rbx,%rbp,8)        /* idx[i] = lo */
    incq    %rbp
    jmp     .Ltail_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
