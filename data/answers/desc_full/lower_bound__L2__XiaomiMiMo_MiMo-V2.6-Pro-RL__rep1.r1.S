/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }   (0 <= t < q)
 *
 * sorted holds n signed longs in non-decreasing order (duplicates allowed),
 * keys and idx hold q signed longs each and none of the arrays overlap.
 *
 * Method: for every key a fixed length branchless binary search is run over
 * the interval [lo,hi], starting with lo = 0, hi = n - 1:
 *
 *       mid = (lo + hi) >> 1
 *       if sorted[mid] < key then lo = mid + 1  else  hi = mid
 *
 * The number of iterations is k = floor(log2 n) + 1 = ceil(log2(n+1)), which
 * is both sufficient and necessary for n entries and n + 1 possible results,
 * so no data dependent branch or late exit test is needed.  The invariant
 * 0 <= lo <= hi + 1 <= n holds throughout, therefore mid is always inside
 * [0,n-1] and no load can ever go out of bounds, even when the real answer
 * is n.
 *
 * All updates use cmov, so the body has no data dependent branches.  Four
 * independent searches are interleaved so that the load of one chain overlaps
 * the dependence chain of the other chains (register budget limits the count
 * to four).
 *
 * Register map inside the batch loop:
 *   rsi = sorted base     rdi = n - 1          rcx = keys pointer
 *   r8  = idx pointer     r15 = iteration cnt  rax = mid   r9 = loaded value
 *   chain 0: lo r10  hi r11  key    0(rcx)
 *   chain 1: lo r12  hi r13  key    8(rcx)
 *   chain 2: lo rbx  hi rbp  key   16(rcx)
 *   chain 3: lo r14  hi rdx  key   24(rcx)
 *   stack slots: 0(end4)  8(end)  16(k)
 *
 * GNU assembler, AT and T syntax, SysV AMD64 ABI, no external calls,
 * SSE2 / AVX / AVX2 are not needed for this scalar search.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               /* slots: end4, end, k */

        /* arguments: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */

        bsrq    %rdi, %r15              /* floor(log2 n), n >= 1 */
        incq    %r15                    /* k = number of iterations */
        movq    %r15, 16(%rsp)          /* save k */
        decq    %rdi                    /* rdi = n - 1, initial value of hi */
        leaq    (%rcx,%rdx,8), %r9      /* end = keys + 8 * q */
        movq    %r9, 8(%rsp)            /* save end */
        cmpq    $4, %rdx
        jb      .Ltail                  /* fewer than 4 keys */
        subq    $32, %r9                /* last batch of four starts here */
        movq    %r9, 0(%rsp)            /* save end4 */

        .p2align 4
.Lbatch:
        xorl    %r10d, %r10d            /* chain 0: lo = 0 */
        movq    %rdi, %r11              /* chain 0: hi = n - 1 */
        xorl    %r12d, %r12d            /* chain 1: lo = 0 */
        movq    %rdi, %r13              /* chain 1: hi = n - 1 */
        xorl    %ebx, %ebx              /* chain 2: lo = 0 */
        movq    %rdi, %rbp              /* chain 2: hi = n - 1 */
        xorl    %r14d, %r14d            /* chain 3: lo = 0 */
        movq    %rdi, %rdx              /* chain 3: hi = n - 1 */
        movq    16(%rsp), %r15          /* iteration counter = k */

        .p2align 4
.Lbatch_bit:
        /* chain 0 */
        leaq    (%r10,%r11), %rax       /* lo + hi */
        shrq    $1, %rax                /* mid */
        movq    (%rsi,%rax,8), %r9      /* v = sorted[mid] */
        cmpq    (%rcx), %r9             /* v - key */
        cmovge  %rax, %r11              /* v >= key : hi = mid */
        leaq    1(%rax), %rax           /* mid + 1, lea keeps the flags */
        cmovl   %rax, %r10              /* v <  key : lo = mid + 1 */

        /* chain 1 */
        leaq    (%r12,%r13), %rax
        shrq    $1, %rax
        movq    (%rsi,%rax,8), %r9
        cmpq    8(%rcx), %r9
        cmovge  %rax, %r13
        leaq    1(%rax), %rax
        cmovl   %rax, %r12

        /* chain 2 */
        leaq    (%rbx,%rbp), %rax
        shrq    $1, %rax
        movq    (%rsi,%rax,8), %r9
        cmpq    16(%rcx), %r9
        cmovge  %rax, %rbp
        leaq    1(%rax), %rax
        cmovl   %rax, %rbx

        /* chain 3 */
        leaq    (%r14,%rdx), %rax
        shrq    $1, %rax
        movq    (%rsi,%rax,8), %r9
        cmpq    24(%rcx), %r9
        cmovge  %rax, %rdx
        leaq    1(%rax), %rax
        cmovl   %rax, %r14

        decq    %r15
        jnz     .Lbatch_bit

        movq    %r10, (%r8)             /* store the four results */
        movq    %r12, 8(%r8)
        movq    %rbx, 16(%r8)
        movq    %r14, 24(%r8)
        addq    $32, %rcx
        addq    $32, %r8
        cmpq    0(%rsp), %rcx           /* more batches left */
        jbe     .Lbatch

.Ltail:                                 /* 0 .. 3 keys remain */
        cmpq    8(%rsp), %rcx
        jae     .Ldone

        .p2align 4
.Lone:
        xorl    %r10d, %r10d            /* lo = 0 */
        movq    %rdi, %r11              /* hi = n - 1 */
        movq    16(%rsp), %r15          /* k */
.Lone_bit:
        leaq    (%r10,%r11), %rax
        shrq    $1, %rax
        movq    (%rsi,%rax,8), %r9
        cmpq    (%rcx), %r9
        cmovge  %rax, %r11
        leaq    1(%rax), %rax
        cmovl   %rax, %r10
        decq    %r15
        jnz     .Lone_bit

        movq    %r10, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        cmpq    8(%rsp), %rcx
        jb      .Lone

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
