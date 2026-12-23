/* histogram: count occurrences of each bin in data[] into hist[]
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */

    .text
    .globl histogram
    .type histogram, @function

histogram:
    /* Save callee-saved registers we'll use: rbx, r12, r13, r14, r15, rbp
     * Actually, we can avoid most callee-saved registers. Let's plan:
     *   rdi = n (loop count for data)
     *   rsi = data pointer
     *   rdx = nbins
     *   rcx = hist pointer
     *
     * We need to zero out hist[0..nbins-1], then iterate over data and increment.
     *
     * Let's use:
     *   rbx = nbins (save it since rdx gets used as loop index maybe)
     *   r12 = hist pointer (save in callee-saved)
     *   r13 = data pointer
     *   r14 = n
     *   r15 = loop counter for zeroing
     *
     * Actually, let me use simpler approach with fewer saved regs.
     *
     * Zeroing loop:
     *   Use rcx (hist), rdx (nbins), and a counter. We can use rax as counter.
     *
     * Counting loop:
     *   Use rsi (data), rdi (n), rcx (hist).
     *
     * Let's save: rbx, r12, r13, r14
     */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdx, %rbx      /* rbx = nbins */
    movq    %rcx, %r12      /* r12 = hist */
    movq    %rsi, %r13      /* r13 = data */
    movq    %rdi, %r14      /* r14 = n */

    /* ---- Zero out hist[0..nbins-1] ---- */
    /* Use movapd or just movq with 0. Let's use movlps/movapd for 128-bit stores. */
    /* Actually, simpler: loop with movq $0. But we can do 16 bytes at a time. */
    /* Let's just do scalar for clarity, or use a vectorized zero fill. */

    /* Zero fill hist using vector stores: 16 bytes per iteration = 2 longs */
    /* nbins might be odd, so handle remainder. */

    /* Save rcx for later (hist ptr is in r12) */
    /* We'll use: r15 = counter for zeroing, rax = temp */

    /* Vector zero fill: store 128 bits (2 longs) at a time */
    /* Let's use movapd with zero register. We need a zeroed XMM. */
    xorps   %xmm0, %xmm0
    /* We'll zero using stores of xmm0 to hist + 16*i for i in 0..(nbins/2 - 1), then handle remainder */

    /* r15 = number of 16-byte chunks = nbins / 2 */
    movq    %rbx, %r15
    shrq    $1, %r15        /* r15 = nbins >> 1 */

    /* rax = hist pointer for zeroing */
    movq    %r12, %rax

zero_loop:
    testq   %r15, %r15
    je      .Lzero_done
    movapd  %xmm0, 0(%rax)
    addq    $16, %rax
    decq    %r15
    jmp     zero_loop

.Lzero_done:
    /* If nbins is odd, zero the last long */
    testq   %rbx, %rbx
    jne     .Lcheck_odd
    /* nbins was 0? No, nbins >= 1 per spec, but handle anyway */
.Lcheck_odd:
    andq    $1, %rbx
    /* But we modified rbx? No, we used r15 for division. rbx still = nbins. */
    /* Wait, we need to check if nbins is odd. Let's recompute: if (nbins & 1) then zero hist + 16*(nbins/2) */
    /* We already used r15 = nbins>>1. If nbins is odd, the last element is at offset 16*r15 = 8*nbins... */
    /* Actually: offset = 16 * (nbins/2) = 8*nbins when nbins is even, but for odd nbins, */
    /* number of 16-byte chunks = (nbins-1)/2 = nbins>>1, and the remaining element is at index nbins-1. */
    /* So: if (nbins & 1) != 0, store 0 at hist + 8*(nbins-1). */

    /* Save nbins parity check: we need original nbins. It's in rbx. */
    /* Let me re-think: I'll just use a simple scalar zero loop to keep it correct and simple. */

    /* Actually, let me redo the zeroing more simply with a scalar loop to avoid bugs. */

    /* Let me restart the zeroing approach cleanly. */
    /* Reset: r12 = hist, rbx = nbins */

    /* Simple scalar zero loop: */
    /* r15 = 0, loop while r15 < rbx: hist[8*r15] = 0, r15++ */

    /* Wait, I already did vector zeroing above but got confused. Let me scrap that and do clean scalar. */

    /* Let me rewrite from scratch with clean logic. */

    /* ---- CLEAN IMPLEMENTATION ---- */

    /* We've already saved rbx, r12, r13, r14 with the values above.
     * But we started the vector zeroing. Let me just do scalar zeroing properly.
     * The code above did some work. Let me just continue from a clean slate mentally
     * and write the final clean version.
     */

    /* I'll restructure: after setting up r12=hist, r13=data, r14=n, rbx=nbins,
     * do scalar zero loop, then scalar count loop.
     */

    /* Zero loop: */
    movq    $0, %r15        /* r15 = i (bin index) */
    cmpq    %r15, %rbx
    jge     .Lzero_end      /* if i >= nbins, skip (always false initially) */

zero_scalar:
    testq   %r15, %r15
    cmpq    %rbx, %r15
    jge     .Lzero_end
    movq    $0, 0(%r12, %r15, 8)
    incq    %r15
    jmp     zero_scalar

.Lzero_end:
    /* Count loop: for i = 0; i < n; i++: hist[data[i]]++ */
    movq    $0, %r15        /* r15 = i (data index) */

count_loop:
    cmpq    %r14, %r15
    jge     .Lcount_end
    movq    0(%r13, %r15, 8), %r8
    incq    0(%r12, %r8, 8)
    incq    %r15
    jmp     count_loop

.Lcount_end:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
