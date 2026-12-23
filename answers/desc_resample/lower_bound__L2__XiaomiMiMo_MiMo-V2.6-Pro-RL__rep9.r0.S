/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 *   idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }   (0 <= t < q)
 *
 * System V AMD64 ABI, GNU assembler (AT&T).  No external calls.
 *
 * Algorithm
 * ---------
 * Each query is answered with a fully branchless binary search:
 *
 *     off = 0; size = n;
 *     while (size > 1) {
 *         half = size >> 1;
 *         if (sorted[off + half - 1] < key) off += half;
 *         size -= half;
 *     }
 *     result = off + (sorted[off] < key);
 *
 * This is the classic "binary search without branches" formulation (it keeps
 * exactly one element of uncertainty in [off, off+1] when size == 1).
 *
 * Four such searches are run in lock step so that the load -> cmp -> cmov
 * dependency chain of one search is hidden behind the other three.
 * Leftover queries (q % 4) are handled by the same search one at a time.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* rdi=n  rsi=sorted  rdx=q  rcx=keys  r8=idx */

        /* Defensive: n == 0  =>  idx[*] = 0 (spec says n >= 1).            */
        testq   %rdi, %rdi
        jnz     .Lsetup
        movq    %rdx, %rcx              /* count = q                       */
        movq    %r8, %rdi               /* dest  = idx                     */
        xorl    %eax, %eax
        rep     stosq
        ret

.Lsetup:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               /* 0(:rsp)=n  8(:rsp)=batches
                                           16(:rsp)=q%3                    */

        movq    %rdi, (%rsp)            /* n                               */
        movq    %rdx, %rax
        andq    $3, %rax
        movq    %rax, 16(%rsp)          /* q & 3                           */
        shrq    $2, %rdx
        movq    %rdx, 8(%rsp)           /* q >> 2                          */
        testq   %rdx, %rdx
        jz      .Ltail

        .p2align 4
.Lbatch:
        /* ---- start a batch of 4 queries -------------------------------- */
        movq    (%rsp), %rbp            /* size = n                        */
        xorl    %r12d, %r12d            /* off0 = 0                        */
        xorl    %r13d, %r13d            /* off1 = 0                        */
        xorl    %r14d, %r14d            /* off2 = 0                        */
        xorl    %r15d, %r15d            /* off3 = 0                        */
        movq    (%rcx), %rax            /* key0                            */
        movq    8(%rcx), %rbx           /* key1                            */
        movq    16(%rcx), %r9           /* key2                            */
        movq    24(%rcx), %r10          /* key3                            */

        cmpq    $1, %rbp
        jbe     .Lbatch_done
        .p2align 4

.Lbatch_loop:
        movq    %rbp, %r11
        shrq    %r11                    /* half = size >> 1                */
        leaq    -8(%rsi, %r11, 8), %rdi /* base = &sorted[off + half - 1]  */
                                        /*         (common for all 4)      */
        /* key 0 */
        cmpq    %rax, (%rdi, %r12, 8)   /* sorted[o+half-1] - key0         */
        leaq    (%r12, %r11, 1), %rdx   /* t = off0 + half                 */
        cmovl   %rdx, %r12
        /* key 1 */
        cmpq    %rbx, (%rdi, %r13, 8)
        leaq    (%r13, %r11, 1), %rdx
        cmovl   %rdx, %r13
        /* key 2 */
        cmpq    %r9,  (%rdi, %r14, 8)
        leaq    (%r14, %r11, 1), %rdx
        cmovl   %rdx, %r14
        /* key 3 */
        cmpq    %r10, (%rdi, %r15, 8)
        leaq    (%r15, %r11, 1), %rdx
        cmovl   %rdx, %r15

        subq    %r11, %rbp              /* size -= half (always)           */
        cmpq    $1, %rbp
        ja      .Lbatch_loop

.Lbatch_done:
        /* result = off + (sorted[off] < key)                              */
        leaq    1(%r12), %rdx
        cmpq    %rax, (%rsi, %r12, 8)
        cmovl   %rdx, %r12
        movq    %r12, (%r8)

        leaq    1(%r13), %rdx
        cmpq    %rbx, (%rsi, %r13, 8)
        cmovl   %rdx, %r13
        movq    %r13, 8(%r8)

        leaq    1(%r14), %rdx
        cmpq    %r9,  (%rsi, %r14, 8)
        cmovl   %rdx, %r14
        movq    %r14, 16(%r8)

        leaq    1(%r15), %rdx
        cmpq    %r10, (%rsi, %r15, 8)
        cmovl   %rdx, %r15
        movq    %r15, 24(%r8)

        addq    $32, %rcx               /* next batch of keys              */
        addq    $32, %r8                /* next batch of results           */
        subq    $1, 8(%rsp)
        jne     .Lbatch

        /* ---- remaining q % 3 queries ---------------------------------- */
.Ltail:
        movq    16(%rsp), %rdx
        testq   %rdx, %rdx
        jz      .Ldone

.Ltail_loop:
        movq    (%rcx), %rax            /* key                             */
        xorl    %r9d, %r9d              /* off = 0                         */
        movq    (%rsp), %rbx            /* size = n                        */

        cmpq    $1, %rbx
        jbe     .Ltail_last
        .p2align 4

.Ltail_search:
        movq    %rbx, %r10
        shrq    %r10                    /* half = size >> 1                */
        leaq    -8(%rsi, %r10, 8), %r11 /* base = &sorted[off + half - 1]  */
        cmpq    %rax, (%r11, %r9, 8)    /* value ? key                     */
        leaq    (%r9, %r10, 1), %r11    /* t = off + half                  */
        cmovl   %r11, %r9
        subq    %r10, %rbx              /* size -= half                    */
        cmpq    $1, %rbx
        ja      .Ltail_search

.Ltail_last:
        leaq    1(%r9), %r10
        cmpq    %rax, (%rsi, %r9, 8)    /* sorted[off] ? key               */
        cmovl   %r10, %r9               /* result = off + (sorted[off]<key)*/
        movq    %r9, (%r8)

        addq    $8, %rcx
        addq    $8, %r8
        subq    $1, 16(%rsp)
        jne     .Ltail_loop

.Ldone:
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
