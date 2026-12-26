/* call-id: 404005 */
/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

   idx[t] = number of elements of sorted[] that are < keys[t]
          = smallest i with i == n or sorted[i] >= keys[t]

   Branchless binary search:
     P    = 1 << floor(log2(n))          (largest power of two <= n)
     cnt  = (sorted[P-1] < key) ? n - P : 0
     for (step = P/2; step; step >>= 1)
         if (sorted[cnt+step-1] < key) cnt += step
     idx[t] = cnt
   All probe indices cnt+step-1 lie in [0, n-1]; the iteration count is
   fixed per call, so the loop is perfectly predicted.
*/
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret                   /* q <= 0: nothing to do (q>=1 per spec) */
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

    bsrq    %r12, %rcx              /* n >= 1 */
    movl    $1, %edi
    shlq    %cl, %rdi               /* rdi = P */

    movq    %r12, %r11
    subq    %rdi, %r11              /* r11 = n - P */

    movq    -8(%r13,%rdi,8), %r10   /* r10 = sorted[P-1], loop invariant */

    xorl    %r9d, %r9d              /* t = 0 */

.Lquery:
    movq    (%r14,%r9,8), %rsi      /* key = keys[t] */

    xorl    %eax, %eax              /* cnt = 0 */
    cmpq    %rsi, %r10              /* sorted[P-1] ? key */
    cmovl   %r11, %rax              /* if sorted[P-1] < key: cnt = n - P */

    movq    %rdi, %rbx              /* step = P */
    shrq    $1, %rbx                /* step = P/2 */
    jz      .Lstore                 /* P == 1 -> done */

.Lstep:
    leaq    (%rax,%rbx), %rcx       /* cand = cnt + step */
    movq    -8(%r13,%rcx,8), %rdx   /* sorted[cnt+step-1] */
    cmpq    %rsi, %rdx
    cmovl   %rcx, %rax              /* if < key: cnt = cand */
    shrq    $1, %rbx
    jnz     .Lstep

.Lstore:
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
