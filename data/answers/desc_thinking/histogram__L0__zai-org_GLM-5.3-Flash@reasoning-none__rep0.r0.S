/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 argument mapping:
 *   rdi = n      -- number of elements in data   (>= 1)
 *   rsi = data   -- const long array of n entries; every value is in [0, nbins-1]
 *   rdx = nbins  -- number of bins in hist       (>= 1)
 *   rcx = hist   -- output array of nbins longs; initial contents undefined
 *
 * Effect:
 *   for (b = 0; b < nbins; b++) hist[b] = 0;
 *   for (i = 0; i < n; i++)     hist[data[i]]++;
 *
 * Strategy:
 *   1) Clear hist with vector (SSE2 movups) stores, 16 bytes per iteration,
 *      plus a scalar store for the possible leftover bin (byte sizes are
 *      always multiples of 8, so at most 8 bytes remain).
 *   2) Count with a tight scalar loop: load data[i], then a single
 *      read-modify-write `hist[data[i]]++` using scaled-index addressing.
 *      Scalar RMW is used for counting because distinct lanes may hit the
 *      same bin, which a SIMD accumulate/scatter scheme could mishandle.
 *
 * No callee-saved registers are touched, no stack frame, no calls made.
 */
        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ---------------------- clear hist[0 .. nbins-1] ---------------------- */
        pxor    %xmm0, %xmm0            /* 16 bytes of zeros                    */
        movq    %rdx,  %rax             /* rax = nbins                          */
        shlq    $3,    %rax             /* rax = nbins * 8 = bytes to clear     */
        movq    %rcx,  %r8              /* r8 = running destination pointer     */
        movq    %rax,  %r9
        shrq    $4,    %r9              /* r9 = number of full 16-byte blocks   */
        jz      .Lz_tail                /* nbins == 1  ->  only 8 bytes to clear*/
.Lz_vec:
        movups  %xmm0, (%r8)            /* store 16 zero bytes                  */
        addq    $16,   %r8
        decq    %r9
        jnz     .Lz_vec
.Lz_tail:
        andq    $15,   %rax             /* leftover bytes: 0 or 8               */
        jz      .Lcount_prep
        movq    $0,    (%r8)            /* clear the single trailing bin        */

        /* ---------------------------- counting loop --------------------------- */
.Lcount_prep:
        testq   %rdi,  %rdi             /* defensive: if n == 0 just return     */
        jz      .Ldone
.Linc:
        movq    (%rsi),       %rax      /* rax = data[i]                        */
        addq    $1,    (%rcx,%rax,8)    /* hist[data[i]]++                      */
        addq    $8,    %rsi             /* advance to next data element         */
        decq    %rdi
        jnz     .Linc
.Ldone:
        ret

        .size   histogram, .-histogram

/* Mark the stack as non-executable; keeps modern GNU ld from warning. */
        .section .note.GNU-stack,"",@progbits
