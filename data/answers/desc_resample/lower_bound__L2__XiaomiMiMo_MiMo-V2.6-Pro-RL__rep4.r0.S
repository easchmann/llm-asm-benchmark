/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V AMD64 ABI:
 *      rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every t in [0, q):
 *      idx[t] = min { i in [0, n] : i = n or sorted[i] >= keys[t] }
 *
 * Strategy: four independent binary searches are run "lock-step", so that the
 * four dependent loads of a search level overlap with each other (memory level
 * parallelism).  Each search keeps the invariant "the answer lies in [L, H]"
 * (H may be n) and performs one step
 *
 *      mid = L + ((H - L) >> 1);
 *      if (sorted[mid] == key)   H = mid;
 *      else                      L = mid + 1;
 *
 * A search with H == L is finished; its step is skipped (otherwise mid could
 * become n and read one element past the array).  Every search converges in
 * floor(log2(n)) + 1 steps, so the outer loop may simply run that many times.
 *
 * Remaining queries (0..3) are handled by the scalar tail loop below.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rdi                    /* n lives at 0(%rsp) for the rcx */
                                        /* reloads at every batch        */

        cmpq    $4, %rdx
        jb      .Ltail

        .p2align 4
.Lbatch:
        movq    (%rsp), %rax            /* rax = n                        */
        movq    %rax, %r10              /* H0                             */
        movq    %rax, %r11              /* H1                             */
        movq    %rax, %r13              /* H2                             */
        movq    %rax, %r15              /* H3                             */
        bsrq    %rax, %rdi              /* floor(log2 n)                  */
        incq    %rdi                    /* iters = floor(log2 n) + 1      */
        xorl    %eax, %eax              /* L0 = 0                         */
        xorl    %ebx, %ebx              /* L1 = 0                         */
        xorl    %r12d, %r12d            /* L2 = 0                         */
        xorl    %r14d, %r14d            /* L3 = 0                         */

        .p2align 4
.Linner:
        /* ---- query 0:  L = rax, H = r10, key = 0(%rcx) ---- */
        movq    %r10, %rbp
        subq    %rax, %rbp              /* w = H - L (ZF iff finished)    */
        je      .Lq0_done
        shrq    $1, %rbp
        addq    %rax, %rbp              /* mid                            */
        movq    (%rsi,%rbp,8), %r9      /* val = sorted[mid]              */
        cmpq    (%rcx), %r9             /* val - key                      */
        cmovgeq %rbp, %r10              /* H = mid            if >= key   */
        incq    %rbp                    /* mid + 1                        */
        cmovgeq %rax, %rbp              /* (mid+1) replaced by L if >= key*/
        movq    %rbp, %rax              /* L                              */
.Lq0_done:

        /* ---- query 1:  L = rbx, H = r11, key = 8(%rcx) ---- */
        movq    %r11, %rbp
        subq    %rbx, %rbp
        je      .Lq1_done
        shrq    $1, %rbp
        addq    %rbx, %rbp
        movq    (%rsi,%rbp,8), %r9
        cmpq    8(%rcx), %r9
        cmovgeq %rbp, %r11
        incq    %rbp
        cmovgeq %rbx, %rbp
        movq    %rbp, %rbx
.Lq1_done:

        /* ---- query 2:  L = r12, H = r13, key = 16(%rcx) ---- */
        movq    %r13, %rbp
        subq    %r12, %rbp
        je      .Lq2_done
        shrq    $1, %rbp
        addq    %r12, %rbp
        movq    (%rsi,%rbp,8), %r9
        cmpq    16(%rcx), %r9
        cmovgeq %rbp, %r13
        incq    %rbp
        cmovgeq %r12, %rbp
        movq    %rbp, %r12
.Lq2_done:

        /* ---- query 3:  L = r14, H = r15, key = 24(%rcx) ---- */
        movq    %r15, %rbp
        subq    %r14, %rbp
        je      .Lq3_done
        shrq    $1, %rbp
        addq    %r14, %rbp
        movq    (%rsi,%rbp,8), %r9
        cmpq    24(%rcx), %r9
        cmovgeq %rbp, %r15
        incq    %rbp
        cmovgeq %r14, %rbp
        movq    %rbp, %r14
.Lq3_done:

        decq    %rdi
        jnz     .Linner

        /* results of the four finished searches */
        movq    %rax, (%r8)
        movq    %rbx, 8(%r8)
        movq    %r12, 16(%r8)
        movq    %r14, 24(%r8)

        leaq    32(%rcx), %rcx
        leaq    32(%r8), %r8
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lbatch

        .p2align 4
.Ltail:                                 /* rdx = 0..3 remaining queries   */
        testq   %rdx, %rdx
        jz      .Lret

.Ltail_one:
        movq    (%rsp), %r10            /* H = n                          */
        xorl    %eax, %eax              /* L = 0                          */
        bsrq    %r10, %rdi
        incq    %rdi                    /* iters                          */
.Ltail_search:
        movq    %r10, %rbp
        subq    %rax, %rbp
        je      .Ltail_store            /* finished                       */
        shrq    $1, %rbp
        addq    %rax, %rbp              /* mid                            */
        movq    (%rsi,%rbp,8), %r9      /* val = sorted[mid]              */
        cmpq    (%rcx), %r9             /* val - key                      */
        cmovgeq %rbp, %r10              /* H = mid            if >= key   */
        incq    %rbp                    /* mid + 1                        */
        cmovgeq %rax, %rbp
        movq    %rbp, %rax              /* L                              */
        decq    %rdi
        jnz     .Ltail_search
.Ltail_store:
        movq    %rax, (%r8)
        leaq    8(%rcx), %rcx
        leaq    8(%r8), %r8
        decq    %rdx
        jnz     .Ltail_one

.Lret:
        popq    %rdi
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack, "", @progbits
