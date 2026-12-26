/* call-id: 010030 */
/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

   idx[t] = number of elements of sorted[] that are < keys[t]
          = smallest i with i == n or sorted[i] >= keys[t]

   Branchless binary search over the half-open range [lo, lo+len):

     P = 1 << floor(log2(n))      largest power of two <= n

     /* Fold the non-power-of-two tail using one overlapping probe:
        the answer lies in [0, P] or in [n-P, n]; these two windows
        together cover [0, n] because n - P <= P.                     */
     lo = 0
     if (sorted[n-P-1+1 ... ]) ...

   Implementation used below (pure "count elements < key" form, which
   naturally produces results in 0..n):

     cnt = 0
     if (n != P) {                      /* n > P */
         /* probe at index n-P-1+... : decide which aligned window */
         if (sorted[P-1] < key) cnt = n - P;   /* shift window right */
     }
     /* now search the window of P elements starting at cnt, i.e.
        indices cnt .. cnt+P-1, with the invariant that the answer is
        in [cnt, cnt+P].                                               */
     for (step = P/2; step; step >>= 1)
         if (sorted[cnt + step - 1] < key) cnt += step;
     /* one final comparison to be able to reach the top of the window */
     if (sorted[cnt] < key) cnt += 1;      /* only when cnt < n       */

   The last step is guarded: if cnt == n the load would be out of range,
   so it is replaced by a conditional move that is only taken when the
   loaded value is valid.  We make it always safe by clamping the load
   index to n-1 and only applying the increment when cnt < n.
*/
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret                   /* q <= 0: nothing to do */
    testq   %rdi, %rdi
    jle     .Lall_zero              /* n <= 0: every answer is 0 */

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n       */
    movq    %rsi, %r13              /* sorted  */
    movq    %rcx, %r14              /* keys    */
    movq    %r8,  %r15              /* idx     */
    movq    %rdx, %rbp              /* q       */

    bsrq    %r12, %rcx              /* n >= 1 => cl = floor(log2 n) */
    movl    $1, %edi
    shlq    %cl, %rdi               /* rdi = P */

    movq    %r12, %r11
    subq    %rdi, %r11              /* r11 = n - P  (0 <= n-P < P)   */

    movq    -8(%r13,%rdi,8), %r10   /* r10 = sorted[P-1], invariant  */

    leaq    -8(%r13,%r12,8), %r8    /* r8 = &sorted[n-1] (clamped load) */

    xorl    %r9d, %r9d              /* t = 0 */

.Lquery:
    movq    (%r14,%r9,8), %rsi      /* key = keys[t] */

    /* select window: cnt = (sorted[P-1] < key) ? n-P : 0 */
    xorl    %eax, %eax
    cmpq    %rsi, %r10
    cmovl   %r11, %rax

    movq    %rdi, %rbx              /* step = P */
    shrq    $1, %rbx                /* step = P/2 */
    jz      .Lfinal                 /* P == 1 */

.Lstep:
    leaq    (%rax,%rbx), %rcx       /* cand = cnt + step */
    movq    -8(%r13,%rcx,8), %rdx   /* sorted[cnt+step-1] */
    cmpq    %rsi, %rdx
    cmovl   %rcx, %rax              /* if < key: cnt = cand */
    shrq    $1, %rbx
    jnz     .Lstep

.Lfinal:
    /* Now cnt in [0, n-1] and the answer is cnt or cnt+1.
       Probe sorted[cnt]; cnt <= n-1 so the load is always in range. */
    movq    (%r13,%rax,8), %rdx
    leaq    1(%rax), %rcx
    cmpq    %rsi, %rdx
    cmovl   %rcx, %rax              /* if sorted[cnt] < key: cnt+1 */

    movq    %rax, (%r15,%r9,8)
    incq    %r9
    cmpq    %rbp, %r9
    jb      .Lquery

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret

.Lall_zero:
    xorl    %eax, %eax
    xorl    %ecx, %ecx
.Lzloop:
    movq    %rax, (%r8,%rcx,8)
    incq    %rcx
    cmpq    %rdx, %rcx
    jb      .Lzloop
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
