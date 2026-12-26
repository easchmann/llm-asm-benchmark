/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * returns into idx[t] the smallest i in [0,n] with (i == n || sorted[i] >= keys[t]).
 * Values are 64-bit signed longs, so all comparisons are signed.
 *
 * SysV ABI: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Strategy: two independent branchless binary searches are run in parallel
 * (queries processed in pairs) so that the load/compare latency chains of the
 * two searches overlap.  Each search keeps the invariant
 *
 *      answer lies in [lo, lo + span)
 *
 * and per step: half = span >> 1, probe = lo + half (always < n while span > 0),
 *
 *      sorted[probe] <  key : lo   = lo + half + 1 ; span = span - half - 1
 *      sorted[probe] >= key :                          span = half
 *
 * terminates with span == 0 and answer == lo.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = n (survives the whole call)  */
        movq    %rsi, %r12              /* r12 = sorted                        */
        movq    %rcx, %r13              /* r13 = keys (advancing)              */
        movq    %r8,  %r14              /* r14 = idx  (advancing)              */
        leaq    (%rcx,%rdx,8), %r15     /* r15 = keys + q  (end pointer)       */

        /* ---- process queries in pairs ------------------------------------ */
.Louter:
        leaq    16(%r13), %r8           /* keys + 2 */
        cmpq    %r8, %r15               /* fewer than 2 queries left?          */
        jb      .Ltail

        movq    (%r13), %rax            /* key A                              */
        movq    8(%r13), %r10           /* key B                              */
        xorl    %ecx, %ecx              /* lo   A = 0                         */
        xorl    %esi, %esi              /* lo   B = 0                         */
        movq    %rbx, %rdx              /* span A = n                         */
        movq    %rbx, %rdi              /* span B = n                         */

.Lpair:
        /* -------------- search A: lo = %rcx, span = %rdx, key = %rax ------ */
        testq   %rdx, %rdx
        jz      .La_done                /* already finished -> freeze lane     */

        movq    %rdx, %r8
        shrq    $1, %r8                 /* r8 = half                           */
        leaq    (%rcx,%r8), %r9         /* r9 = probe = lo + half              */
        movq    (%r12,%r9,8), %r9       /* r9 = sorted[probe]                  */
        leaq    1(%rcx,%r8), %r11       /* r11 = lo + half + 1 (candidate lo)  */
        subq    %r8, %rdx
        decq    %rdx                    /* span - half - 1 (candidate span)    */

        cmpq    %rax, %r9               /* sorted[probe] ? key (signed)        */
        cmovge  %r8, %rdx               /* value >= key : span = half          */
        cmovl   %r11, %rcx              /* value <  key : lo   = lo+half+1     */
.La_done:

        /* -------------- search B: lo = %rsi, span = %rdi, key = %r10 ------ */
        testq   %rdi, %rdi
        jz      .Lb_done

        movq    %rdi, %r8
        shrq    $1, %r8
        leaq    (%rsi,%r8), %r9
        movq    (%r12,%r9,8), %r9
        leaq    1(%rsi,%r8), %r11
        subq    %r8, %rdi
        decq    %rdi

        cmpq    %r10, %r9
        cmovge  %r8, %rdi
        cmovl   %r11, %rsi
.Lb_done:

        movq    %rdx, %r8
        orq     %rdi, %r8               /* both searches finished?             */
        jne     .Lpair

        movq    %rcx, (%r14)            /* idx[t]   = result A                 */
        movq    %rsi, 8(%r14)           /* idx[t+1] = result B                 */
        addq    $16, %r13
        addq    $16, %r14
        jmp     .Louter

        /* ---- one possible leftover query --------------------------------- */
.Ltail:
        cmpq    %r13, %r15
        je      .Ldone

        movq    (%r13), %rax            /* key                                */
        xorl    %ecx, %ecx              /* lo = 0                             */
        movq    %rbx, %rdx              /* span = n                           */
        testq   %rdx, %rdx
        jz      .Lstr_done

.Lsingle:
        movq    %rdx, %r8
        shrq    $1, %r8
        leaq    (%rcx,%r8), %r9
        movq    (%r12,%r9,8), %r9
        leaq    1(%rcx,%r8), %r11
        subq    %r8, %rdx
        decq    %rdx
        cmpq    %rax, %r9
        cmovge  %r8, %rdx
        cmovl   %r11, %rcx
        testq   %rdx, %rdx
        jne     .Lsingle

.Lstr_done:
        movq    %rcx, (%r14)

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
