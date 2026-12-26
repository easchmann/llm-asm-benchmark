/*
 * histogram.S - x86-64, GNU assembler (AT&T syntax), Linux System V ABI
 *
 *   void histogram(long n, const long *data, long nbins, long *hist);
 *
 * Computes   hist[b] = |{ i : data[i] == b }|   for 0 <= b < nbins.
 *
 * Argument registers (System V AMD64):
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Notes:
 *   - data and hist do not overlap; values of data are in [0, nbins-1],
 *     so no bounds checking is required.
 *   - hist must be zero-initialized (output-only, contents undefined).
 *   - Leaf function: no stack frame, no calls, only caller-saved
 *     registers are touched.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* Relocate the arguments out of rdi/rcx because the block-zeroing
           step (rep stosq) clobbers them. rax/r8-r11 are all caller-saved
           and we never call anything, so they are free scratch space.   */
        movq    %rsi, %r8               /* r8  = data (rover pointer)       */
        movq    %rdi, %r9               /* r9  = n                          */
        movq    %rcx, %r10              /* r10 = hist                       */

        /* ---- Phase 1: zero hist[0 .. nbins-1] ------------------------ */
        movq    %rcx, %rdi              /* rdi = destination = hist         */
        movq    %rdx, %rcx              /* rcx = element count = nbins      */
        xorl    %eax, %eax              /* rax = fill value (0)             */
        cld                             /* ensure forward direction         */
        rep stosq                       /* nbins quadwords of zeros         */

        /* ---- Phase 2: counting --------------------------------------- */
        /* hist[data[i]]++ for every element. Two elements per iteration
           to amortize loop overhead; an odd n leaves a one-element tail.
           Both loads are issued back to back so the two independently
           addressed read-modify-writes can overlap as much as possible. */
        movq    %r9, %rax               /* rax = n                          */
        andl    $1, %eax                /* eax = n & 1  (tail flag)         */
        shrq    $1, %r9                 /* r9  = n / 2  (pair count)        */
        je      .Ltail                  /* n < 2: go straight to the tail   */

        .p2align 4
.Lpair_loop:
        movq    (%r8), %rdx             /* v0 = data[i]                     */
        movq    8(%r8), %r11            /* v1 = data[i+1]                   */
        addq    $16, %r8                /* advance rover by two longs       */
        incq    (%r10,%rdx,8)           /* hist[v0] += 1                    */
        incq    (%r10,%r11,8)           /* hist[v1] += 1                    */
        decq    %r9
        jne     .Lpair_loop

.Ltail:
        testl   %eax, %eax              /* odd n?                           */
        je      .Ldone
        movq    (%r8), %rdx             /* v = data[n-1]                    */
        incq    (%r10,%rdx,8)           /* hist[v] += 1                     */
.Ldone:
        ret

        .size   histogram, .-histogram

        /* Mark the stack as non-executable (avoids linker warnings
           on modern toolchains). */
        .section .note.GNU-stack,"",@progbits
