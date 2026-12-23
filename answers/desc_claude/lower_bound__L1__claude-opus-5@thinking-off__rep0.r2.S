/* call-id: 606707 */
/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

   idx[t] = number of elements of sorted[] that are < keys[t]
          = smallest i with i == n or sorted[i] >= keys[t]

   Branchless binary search:

     P = 1 << floor(log2(n))    -- largest power of two <= n
     cnt = (sorted[P-1] < key) ? n - P : 0
       (0 <= n-P < P, so the two candidate windows [0,P] and [n-P,n]
        overlap and together cover [0,n])
     for (step = P/2; step; step >>= 1)
         if (sorted[cnt + step - 1] < key) cnt += step
     -- now cnt is in [0, n-1]; one last probe reaches the top
     if (sorted[cnt] < key) cnt += 1
*/
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret
    testq   %rdi, %rdi
    jle     .Lall_zero

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n      */
    movq    %rsi, %r13              /* sorted */
    movq    %rcx, %r14              /* keys   */
    movq    %r8,  %r15              /* idx    */
    movq    %rdx, %rbp              /* q      */

    bsrq    %r12, %rcx              /* cl = floor(log2 n), n >= 1 */
    movl    $1, %edi
    shlq    %cl, %rdi               /* rdi = P */

    movq    %r12, %r11
    subq    %rdi, %r11              /* r11 = n - P */

    movq    -8(%r13,%rdi,8), %r10   /* r10 = sorted[P-1] */

    xorl    %r9d, %r9d              /* t = 0 */

.Lquery:
    movq    (%r14,%r9,8), %rsi      /* key = keys[t] */

    xorl    %eax, %eax
    cmpq    %rsi, %r10
    cmovl   %r11, %rax              /* cnt = (sorted[P-1] < key) ? n-P : 0 */

    movq    %rdi, %rbx
    shrq    $1, %rbx                /* step = P/2 */
    jz      .Lfinal

.Lstep:
    leaq    (%rax,%rbx), %rcx       /* cand = cnt + step */
    movq    -8(%r13,%rcx,8), %rdx   /* sorted[cand-1] */
    cmpq    %rsi, %rdx
    cmovl   %rcx, %rax
    shrq    $1, %rbx
    jnz     .Lstep

.Lfinal:
    /* cnt in [0, n-1]; load is always in range */
    movq    (%r13,%rax,8), %rdx
    leaq    1(%rax), %rcx
    cmpq    %rsi, %rdx
    cmovl   %rcx, %rax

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
