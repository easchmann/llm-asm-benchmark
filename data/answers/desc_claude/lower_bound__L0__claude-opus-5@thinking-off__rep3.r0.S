    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   rdi = n        number of elements in sorted[]
 *   rsi = sorted   non-decreasing array of long (may contain duplicates)
 *   rdx = q        number of queries
 *   rcx = keys     query keys
 *   r8  = idx      output array of q longs
 *
 * Branchless binary search on (lo, len) with len = hi - lo:
 *
 *   lo = 0; len = n;
 *   while (len > 0) {
 *       half  = len >> 1;            // len > 0, so >>1 == /2
 *       probe = lo + half;           // identical to reference `mid`
 *       if (sorted[probe] < key) { lo = probe + 1; len -= half + 1; }
 *       else                     { len = half; }
 *   }
 *   idx[t] = lo;
 *
 * Equivalence with the reference loop (mid = lo + (hi-lo)/2):
 *   probe == mid.
 *   "<"  : lo' = mid+1, hi' = hi   -> len' = hi-mid-1 = len-half-1
 *   else : lo' = lo,    hi' = mid  -> len' = mid-lo    = half
 * Ties/duplicates behave identically because the comparison is identical.
 *
 * The two updates use cmovq, so the inner loop has no key-dependent
 * branch; the only branch is the loop termination test, whose trip
 * count depends solely on n.
 */

    .p2align 4
lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jle     .Ldone                      /* q <= 0: nothing to do */

    movq    %rcx, %rbp                  /* rbp = keys   */
    xorl    %ecx, %ecx                  /* rcx = t = 0  */

    .p2align 4
.Lquery_loop:
    movq    0(%rbp,%rcx,8), %r10        /* r10 = key = keys[t] */
    xorl    %eax, %eax                  /* rax = lo  = 0       */
    movq    %rdi, %r11                  /* r11 = len = n       */

    testq   %r11, %r11
    jle     .Lstore                     /* defensive: n <= 0 -> lo = 0 */

    .p2align 4
.Lsearch:
    movq    %r11, %rbx
    shrq    $1, %rbx                    /* rbx = half = len >> 1        */

    leaq    (%rax,%rbx,1), %r12         /* r12 = probe = lo + half      */

    movq    %r11, %r13
    subq    %rbx, %r13
    decq    %r13                        /* r13 = len - half - 1         */

    cmpq    %r10, (%rsi,%r12,8)         /* compare sorted[probe] vs key */

    leaq    1(%r12), %r12               /* r12 = probe + 1              */
    cmovlq  %r12, %rax                  /* lo  = probe+1  if  <         */
    cmovlq  %r13, %rbx                  /* len = len-half-1 if <, else half */
    movq    %rbx, %r11

    testq   %r11, %r11
    jg      .Lsearch

.Lstore:
    movq    %rax, (%r8,%rcx,8)          /* idx[t] = lo */
    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lquery_loop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound
