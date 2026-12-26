/*
 *  lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *  idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }   (0 <= t < q)
 *
 *  x86-64 System V, GNU assembler (AT&T syntax).
 *
 *  Register conventions inside the function:
 *      rdi = n            rsi = sorted        rdx = remaining q
 *      rcx = keys cursor  r8  = idx  cursor
 *      chain A:  r11 = key, rax = lo, r9 = hi, r10 = scratch
 *      chain B:  r12 = key, r13 = lo, r14 = hi, r15 = scratch
 *
 *  The two binary searches are interleaved so that the load latency of one
 *  chain is hidden by the work of the other one.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %r12                    /* callee-saved regs used by chain B */
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdx, %rdx              /* q <= 0 -> nothing to do          */
        jle     .Ldone
        testq   %rdi, %rdi              /* n <= 0 -> every answer is 0      */
        jle     .Lzero

        .p2align 4
.Louter:
        cmpq    $2, %rdx                /* at least two queries left?       */
        jb      .Ltail                  /* no: 0 or 1 query remains         */

        movq    (%rcx), %r11            /* keyA = keys[t]                   */
        movq    8(%rcx), %r12           /* keyB = keys[t+1]                 */
        xorl    %eax, %eax              /* loA = 0                          */
        movq    %rdi, %r9               /* hiA = n                          */
        xorl    %r13d, %r13d            /* loB = 0                          */
        movq    %rdi, %r14              /* hiB = n                          */

        .p2align 4
.Lpair:
        /* ---------- chain A: one binary search step ---------- */
        cmpq    %r9, %rax               /* loA >= hiA ? -> already done     */
        jae     .La_done
        leaq    (%rax,%r9), %r10        /* lo + hi                          */
        shrq    $1, %r10                /* mid = (lo + hi) >> 1             */
        cmpq    %r11, (%rsi,%r10,8)     /* flags = sorted[mid] - key        */
        cmovge  %r10, %r9               /* sorted[mid] >= key -> hi = mid   */
        leaq    1(%r10), %r10           /* mid + 1 (does not touch flags)   */
        cmovl   %r10, %rax              /* sorted[mid] <  key -> lo = mid+1 */
.La_done:

        /* ---------- chain B: one binary search step ---------- */
        cmpq    %r14, %r13              /* loB >= hiB ? -> already done     */
        jae     .Lb_done
        leaq    (%r13,%r14), %r15
        shrq    $1, %r15
        cmpq    %r12, (%rsi,%r15,8)
        cmovge  %r15, %r14
        leaq    1(%r15), %r15
        cmovl   %r15, %r13
.Lb_done:

        /* keep going while at least one of the two searches is open;
           each open search strictly shrinks, so the loop terminates.       */
        cmpq    %r9, %rax
        jb      .Lpair
        cmpq    %r14, %r13
        jb      .Lpair

        movq    %rax, (%r8)             /* idx[t]   = loA (= hiA)           */
        movq    %r13, 8(%r8)            /* idx[t+1] = loB (= hiB)           */
        addq    $16, %rcx
        addq    $16, %r8
        subq    $2, %rdx
        jmp     .Louter

        .p2align 4
.Ltail:                                 /* 0 or 1 query left                */
        testq   %rdx, %rdx
        jle     .Ldone

        movq    (%rcx), %r11            /* single, unpaired binary search   */
        xorl    %eax, %eax
        movq    %rdi, %r9
        .p2align 4
.Lsingle:
        leaq    (%rax,%r9), %r10
        shrq    $1, %r10
        cmpq    %r11, (%rsi,%r10,8)
        cmovge  %r10, %r9
        leaq    1(%r10), %r10
        cmovl   %r10, %rax
        cmpq    %r9, %rax
        jb      .Lsingle

        movq    %rax, (%r8)             /* idx[q-1] */

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .p2align 4
.Lzero:                                 /* n <= 0: every lower bound is 0   */
        xorl    %eax, %eax
.Lzero_loop:
        movq    %rax, (%r8)
        addq    $8, %r8
        decq    %rdx
        jne     .Lzero_loop
        jmp     .Ldone

        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
