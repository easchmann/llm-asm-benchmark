/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:
 *   rdi = n      (number of elements in data)
 *   rsi = data   (pointer to n longs, all values in [0, nbins-1])
 *   rdx = nbins  (number of bins)
 *   rcx = hist   (pointer to nbins longs, output only)
 *
 * Implementation:
 *   1) hist[0 .. nbins-1] is zeroed with 256-bit AVX2 stores,
 *      with a scalar (single-qword) tail for the last 0..3 bins.
 *   2) The counting loop scans data four elements at a time; the four
 *      load / read-modify-write sequences are independent of each other,
 *      which gives the out-of-order engine enough ILP and memory-level
 *      parallelism to hide the store-to-load forwarding latency that
 *      dominates a histogram loop.  A scalar tail handles the last 0..3
 *      elements.
 *
 * Only caller-saved registers are used, so no stack frame is needed and
 * nothing has to be saved/restored.  Only SSE2/AVX/AVX2 is used.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* --- copy the arguments to working registers ---------------- */
        movq    %rdi, %r8               /* r8  = n                  */
        movq    %rdx, %r9               /* r9  = nbins              */
        movq    %rdx, %r11              /* r11 = bins left to zero   */
        movq    %rcx, %r10              /* r10 = hist (walk pointer) */

        /* --- phase 1: hist[0 .. nbins-1] = 0 ------------------------ */
        vpxor   %ymm0, %ymm0, %ymm0     /* 4 zeroed 64-bit lanes     */

        movq    %r11, %rax
        shrq    $2, %rax                /* rax = nbins / 4           */
        jz      .Lzero_tail             /* fewer than 4 bins         */

        .p2align 4
.Lzero_vec:
        vmovdqu %ymm0, (%r10)           /* store 4 bins at a time    */
        addq    $32, %r10
        decq    %rax
        jnz     .Lzero_vec

.Lzero_tail:                            /* nbins & 3 bins remain     */
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lcount_setup
.Lzero_q:
        movq    $0, (%r10)
        addq    $8, %r10
        decq    %rax
        jnz     .Lzero_q

        /* --- phase 2: count the data -------------------------------- */
.Lcount_setup:
        movq    %r8, %rax
        shrq    $2, %rax                /* rax = n / 4 groups        */
        jz      .Ltail                  /* n < 4                     */

        .p2align 4
.Lloop4:
        movq    (%rsi), %rdx            /* load data[i+0]            */
        incq    (%rcx,%rdx,8)           /* hist[data[i+0]]++         */
        movq    8(%rsi), %rdx           /* load data[i+1]            */
        incq    (%rcx,%rdx,8)           /* hist[data[i+1]]++         */
        movq    16(%rsi), %rdx          /* load data[i+2]            */
        incq    (%rcx,%rdx,8)           /* hist[data[i+2]]++         */
        movq    24(%rsi), %rdx          /* load data[i+3]            */
        incq    (%rcx,%rdx,8)           /* hist[data[i+3]]++         */
        addq    $32, %rsi               /* advance the data pointer  */
        decq    %rax
        jnz     .Lloop4

.Ltail:                                 /* n & 3 elements remain     */
        movq    %r8, %rax
        andq    $3, %rax
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi), %rdx
        incq    (%rcx,%rdx,8)
        addq    $8, %rsi
        decq    %rax
        jnz     .Ltail_loop

.Ldone:
        vzeroupper                      /* keep the caller's SSE fast */
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
