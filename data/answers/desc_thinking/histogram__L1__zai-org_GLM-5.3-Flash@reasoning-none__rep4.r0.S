/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * GNU assembler (AT&T syntax), x86-64 Linux, System V AMD64 ABI:
 *   rdi = n,  rsi = data,  rdx = nbins,  rcx = hist
 *
 * Computes:  hist[0..nbins-1] = 0;  then for i in 0..n-1: hist[data[i]]++.
 *
 * Only the x86-64 baseline ISA (including SSE2) is used, so this runs on
 * every x86-64 Linux machine.  Leaf function: no calls, no stack frame,
 * only caller-saved registers are touched (rax, r8, r9; rdi/rsi/rcx/rdx
 * are argument/scratch registers per the ABI).
 */
        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ---- Phase 1: set every element of hist to 0 ------------------ */
        /* Zero 16 bytes (two longs) per iteration with an unaligned SSE2   */
        /* store, then handle the remainder with at most one scalar store.  */
        pxor    %xmm0, %xmm0            /* xmm0 = 128 zero bits          */
        movq    %rcx,  %r8              /* r8 = running pointer          */
        movq    %rdx,  %r9              /* r9 = elements remaining       */
        cmpq    $2,    %r9
        jb      .Lzero_tail
.Lzero_vec:
        movdqu  %xmm0, (%r8)            /* store 2 zeroed longs          */
        addq    $16,   %r8
        subq    $2,    %r9
        cmpq    $2,    %r9
        jae     .Lzero_vec
.Lzero_tail:
        testq   %r9,   %r9
        je      .Lzero_done
        movq    $0,    (%r8)            /* exactly one element left      */
.Lzero_done:
        /* hist is now fully zeroed; r8/r9 are dead.                       */

        /* ---- Phase 2: counting loop ----------------------------------- */
        /* n >= 1 by contract, but the test below keeps the loop generic.   */
        testq   %rdi,  %rdi             /* n == 0 ?                      */
        je      .Ldone
.Lcount:
        movq    (%rsi), %rax            /* rax = data[i] (in 0..nbins-1) */
        incq    (%rcx,%rax,8)           /* hist[data[i]] += 1            */
        addq    $8,    %rsi             /* advance data pointer          */
        decq    %rdi                    /* --i                           */
        jne     .Lcount
.Ldone:
        ret

        .size   histogram, .-histogram
