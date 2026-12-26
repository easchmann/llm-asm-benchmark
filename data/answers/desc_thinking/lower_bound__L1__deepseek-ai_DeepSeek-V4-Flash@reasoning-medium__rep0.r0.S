/* lower_bound: for each query key, compute first index in sorted where sorted[i] >= key */
    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    /* Save callee-saved register we will use */
    pushq   %r12

    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    movq    %rdi, %r10          /* r10 = n */
    movq    %rcx, %r11          /* r11 = keys */

    xorl    %r9d, %r9d          /* i = 0 */

    /* Loop over q queries */
.Lloop:
    cmpq    %rdx, %r9           /* if i >= q, done */
    jge     .Lend

    /* Load key = keys[i] */
    movq    (%r11,%r9,8), %r12

    /* Binary search: low = 0, high = n */
    xorl    %ecx, %ecx          /* low = 0 */
    movq    %r10, %rdi          /* high = n */

.Lbsearch:
    cmpq    %rdi, %rcx          /* low < high ? */
    jge     .Lfound             /* if low >= high, found answer */

    /* mid = low + (high - low) / 2 */
    movq    %rdi, %rax          /* rax = high */
    subq    %rcx, %rax          /* rax = high - low */
    sarq    $1, %rax            /* rax = (high - low) / 2 */
    addq    %rcx, %rax          /* rax = mid */

    /* Compare sorted[mid] with key */
    cmpq    %r12, (%rsi,%rax,8) /* sorted[mid] - key */
    jl      .Lsmall             /* if sorted[mid] < key, move low up */
    movq    %rax, %rdi          /* high = mid */
    jmp     .Lbsearch

.Lsmall:
    leaq    1(%rax), %rcx       /* low = mid + 1 */
    jmp     .Lbsearch

.Lfound:
    /* idx[i] = low */
    movq    %rcx, (%r8,%r9,8)
    incq    %r9
    jmp     .Lloop

.Lend:
    popq    %r12
    ret
    .size lower_bound, .-lower_bound
