/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * SysV AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 *  - zeroing of hist is done with 32-byte AVX stores (aligned middle part),
 *    with small scalar loops for the prologue/tail that must stay in bounds.
 *  - the counting loop is 16x unrolled with a software prefetch, and the data
 *    stream is processed in blocks of min(n, clamp(nbins, 256, 4096)) elements
 *    so that the histogram cache lines touched inside a block stay warm.
 */

    .text
    .p2align 5
    .globl  histogram
    .type   histogram, @function
histogram:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* n      */
    movq    %rsi, %r12              /* data   */
    movq    %rdx, %r13              /* nbins  */
    movq    %rcx, %r15              /* hist   */

    /* --------------------- zero hist --------------------- */
    vpxor   %xmm0, %xmm0, %xmm0     /* ymm0 = 0 (VEX also clears the top half) */

    movq    %r15, %r14              /* write cursor          */
    movq    %r13, %r10              /* remaining elements    */

    cmpq    $4, %r10
    jb      .Lz_small               /* fewer than 4 bins: plain scalar */

    /* up to 3 leading stores to make the cursor 32-byte aligned */
    movq    %r14, %rax
    andq    $31, %rax               /* 0, 8, 16 or 24 */
    jz      .Lz_bulk
    negq    %rax
    addq    $32, %rax
    shrq    $3, %rax                /* 1..3 leading longs */
    subq    %rax, %r10
.Lz_lead:
    movq    $0, (%r14)
    addq    $8, %r14
    decq    %rax
    jnz     .Lz_lead

.Lz_bulk:
    movq    %r10, %rax
    shrq    $2, %rax                /* number of 32-byte chunks */
    jz      .Lz_tail
.Lz_bulk_loop:
    vmovdqa %ymm0, (%r14)
    addq    $32, %r14
    decq    %rax
    jnz     .Lz_bulk_loop

.Lz_tail:                           /* at most 3 elements left */
    andq    $3, %r10
    jz      .Lmain
.Lz_tail_loop:
    movq    $0, (%r14)
    addq    $8, %r14
    decq    %r10
    jnz     .Lz_tail_loop
    jmp     .Lmain

.Lz_small:                          /* nbins < 4 */
    testq   %r10, %r10
    jz      .Lmain
.Lz_small_loop:
    movq    $0, (%r14)
    addq    $8, %r14
    decq    %r10
    jnz     .Lz_small_loop

    /* -------------------- count the data -------------------- */
.Lmain:
    testq   %rbx, %rbx
    jz      .Ldone

    /* block size = min(n, clamp(nbins, 256, 4096)) */
    movq    %r13, %r8
    cmpq    $4096, %r8
    jbe     1f
    movq    $4096, %r8
1:  cmpq    $256, %r8
    jae     2f
    movq    $256, %r8
2:  cmpq    %rbx, %r8
    jbe     3f
    movq    %rbx, %r8
3:  movq    %rbx, %r9               /* r9 = elements still to process */

.Lblock:
    movq    %r8, %r11               /* elements in this block */
    cmpq    %r9, %r11
    jbe     4f
    movq    %r9, %r11
4:  movq    %r11, %r10              /* inner loop counter */

    cmpq    $16, %r10
    jb      .Linner_tail

.Linner_body:
    prefetcht0  512(%r12)
    movq    (%r12), %rax
    addq    $1, (%r15, %rax, 8)
    movq    8(%r12), %rcx
    addq    $1, (%r15, %rcx, 8)
    movq    16(%r12), %rdx
    addq    $1, (%r15, %rdx, 8)
    movq    24(%r12), %rsi
    addq    $1, (%r15, %rsi, 8)
    movq    32(%r12), %rdi
    addq    $1, (%r15, %rdi, 8)
    movq    40(%r12), %rax
    addq    $1, (%r15, %rax, 8)
    movq    48(%r12), %rcx
    addq    $1, (%r15, %rcx, 8)
    movq    56(%r12), %rdx
    addq    $1, (%r15, %rdx, 8)
    movq    64(%r12), %rsi
    addq    $1, (%r15, %rsi, 8)
    movq    72(%r12), %rdi
    addq    $1, (%r15, %rdi, 8)
    movq    80(%r12), %rax
    addq    $1, (%r15, %rax, 8)
    movq    88(%r12), %rcx
    addq    $1, (%r15, %rcx, 8)
    movq    96(%r12), %rdx
    addq    $1, (%r15, %rdx, 8)
    movq    104(%r12), %rsi
    addq    $1, (%r15, %rsi, 8)
    movq    112(%r12), %rdi
    addq    $1, (%r15, %rdi, 8)
    movq    120(%r12), %rax
    addq    $1, (%r15, %rax, 8)
    addq    $128, %r12
    subq    $16, %r10
    cmpq    $16, %r10
    jae     .Linner_body

.Linner_tail:
    testq   %r10, %r10
    jz      .Lblock_end
.Linner_tail_loop:
    movq    (%r12), %rax
    addq    $1, (%r15, %rax, 8)
    addq    $8, %r12
    decq    %r10
    jnz     .Linner_tail_loop

.Lblock_end:
    subq    %r11, %r9
    jnz     .Lblock

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   histogram, .-histogram
