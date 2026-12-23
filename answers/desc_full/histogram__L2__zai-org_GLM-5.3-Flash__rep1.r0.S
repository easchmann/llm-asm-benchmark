/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Computes a histogram: hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.
 *
 * System V AMD64 arguments:
 *   rdi = n        (number of elements in data)
 *   rsi = data     (array of n 64-bit signed values, each in [0, nbins-1])
 *   rdx = nbins    (number of bins)
 *   rcx = hist     (output array of nbins 64-bit counters, uninitialized)
 */

    .text
    .globl histogram
    .p2align 4

histogram:
    push %rbx
    mov  %rcx, %rbx             /* rbx = base of hist (callee-saved) */

    /* ------------------------------------------------------------------
     * First pass: zero the entire hist array.
     * Process 16 bins (128 bytes) per iteration using AVX2 256-bit stores,
     * then clear the remaining (nbins & 15) bins one at a time.
     * ------------------------------------------------------------------ */
    mov  %rdx, %r8
    mov  %rdx, %r9
    andq $15, %r8               /* r8 = nbins % 16  (tail bins)        */
    shrq $4, %r9                /* r9 = nbins / 16  (full 128B blocks) */

    testq %r9, %r9
    jz   .Lzero_tail

    vpxor %ymm0, %ymm0, %ymm0
    /* rcx (hist cursor) walks through the full blocks */
.Lzero_blocks:
    vmovdqu %ymm0, (%rcx)
    vmovdqu %ymm0, 32(%rcx)
    vmovdqu %ymm0, 64(%rcx)
    vmovdqu %ymm0, 96(%rcx)
    addq  $128, %rcx
    decq  %r9
    jnz   .Lzero_blocks

.Lzero_tail:
    testq %r8, %r8
    jz    .Lcount_init
.Lzero_tail_loop:
    movq $0, (%rcx)
    addq $8, %rcx
    decq %r8
    jnz  .Lzero_tail_loop

    /* ------------------------------------------------------------------
     * Second pass: count.
     * For each element value v = data[i], increment hist[v].
     * Values are guaranteed to be in [0, nbins-1], so no bounds check
     * is needed.  (rbx = hist base, rsi = data cursor)
     * ------------------------------------------------------------------ */
.Lcount_init:
    mov  %rdi, %r10             /* r10 = remaining elements            */
.Lcount_loop:
    mov  (%rsi), %rax           /* rax = data[i]                       */
    incq (%rbx,%rax,8)          /* hist[data[i]]++                     */
    addq $8, %rsi
    decq %r10
    jnz  .Lcount_loop

    pop  %rbx
    ret

    .section .note.GNU-stack,"",@progbits
