    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /* System V: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx */

    pushq   %rbp
    movq    %rsp, %rbp

    /* Save callee-saved registers we use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Get ready: 
       rdi = n
       rsi = sorted
       rdx = q
       rcx = keys
       r8  = idx
    */

    /* For each key, do binary search */
    xorl    %r9d, %r9d          /* key index i = 0 */
.Lloop_keys:
    cmpq    %rdx, %r9
    jge     .Ldone

    /* Load current key */
    movq    (%rcx,%r9,8), %r10   /* key = keys[i] */

    /* Binary search in sorted for first >= key */
    xorl    %r11d, %r11d        /* low = 0 */
    movq    %rdi, %r12          /* high = n (already in rdi) */

.Lbinary_search:
    cmpq    %r12, %r11
    jge     .Lfound             /* low >= high => done */

    leaq    (%r11,%r12), %r13
    shrq    %r13                /* mid = (low + high) / 2 */

    movq    (%rsi,%r13,8), %r14  /* sorted[mid] */
    cmpq    %r10, %r14
    jl      .Lupdate_low        /* if sorted[mid] < key, low = mid+1 */

    /* else high = mid */
    movq    %r13, %r12
    jmp     .Lbinary_search

.Lupdate_low:
    leaq    1(%r13), %r11
    jmp     .Lbinary_search

.Lfound:
    /* store result: idx[i] = low */
    movq    %r11, (%r8,%r9,8)

    incq    %r9
    jmp     .Lloop_keys

.Ldone:
    /* restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
