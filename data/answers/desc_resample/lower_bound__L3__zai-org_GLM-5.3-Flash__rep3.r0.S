# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each key, find the index of the first element of sorted[] that is
# >= key, or n if no such element exists, using a branchless-style
# binary search (cmov).
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    /* Save callee-saved registers we use. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Register assignment inside the loops:
       rdi : n                       (constant)
       rsi : sorted base pointer     (constant)
       rdx : remaining query count
       rcx : current key pointer      (advances)
       r8  : current output pointer   (advances)
       rbx : current key value
       rbp : current candidate position r
       r12 : remaining search window m
       r13 : half of the window
       r14 : scratch (r + half, and final r + 1)
       rax : loaded sorted element                                        */

.Lkey_loop:
    movq    (%rcx), %rbx          /* key = *keys */
    addq    $8, %rcx              /* advance key pointer */
    xorl    %ebp, %ebp            /* r = 0 */
    movq    %rdi, %r12            /* m = n */

.Lsearch_loop:
    cmpq    $1, %r12
    jbe     .Lfinal               /* while (m > 1) */

    movq    %r12, %r13
    shrq    $1, %r13              /* half = m / 2 */

    leaq    (%rbp,%r13), %r14     /* r14 = r + half */
    /* load sorted[r + half - 1] */
    movq    -8(%rsi,%r14,8), %rax

    cmpq    %rbx, %rax            /* sorted[r+half-1] < key ? */
    cmovl   %r14, %rbp            /* if so, r += half */
    subq    %r13, %r12            /* m -= half */
    jmp     .Lsearch_loop

.Lfinal:
    leaq    1(%rbp), %r14         /* candidate result r + 1 */

    /* if (sorted[r] < key) r = r + 1; else r stays */
    cmpq    %rbx, (%rsi,%rbp,8)   /* sorted[r] < key ? */
    cmovl   %r14, %rbp

    movq    %rbp, (%r8)           /* *idx = r */
    addq    $8, %r8               /* advance output pointer */

    decq    %rdx                  /* --q */
    jne     .Lkey_loop

    /* Restore callee-saved registers and return. */
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
