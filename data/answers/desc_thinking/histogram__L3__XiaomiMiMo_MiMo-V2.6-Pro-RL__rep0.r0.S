/* x86-64 implementation of
 *   void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   1) Zero hist.
 *   2) If the histogram is relatively small (nbins <= 512) and there is
 *      enough data (n >= 20*nbins), accumulate four independent partial
 *      histograms in partial arrays (all of them fit in L1) and sum them
 *      at the end.  This removes the store/load serialization of the
 *      single-array accumulation and keeps all hot data into L1.
 *   3) Otherwise accumulate directly into hist.
 *   Both loops are unrolled by 8 elements.
 */

        .text
        .globl  histogram
        .type   histogram,@function
        .p2align 4
histogram:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %rbp              /* rbp = hist  */
        movq    %rdx, %rbx              /* rbx = nbins */
        movq    %rdi, %rdx              /* rdx = n     */
        /* rsi = data (stays unchanged here) */

        /* ---- zero the output histogram ---- */
        movq    %rbp, %rdi
        movq    %rbx, %rcx
        xorl    %eax, %eax
        rep     stosq                   /* hist[0 .. nbins-1] = 0 */

        /* ---- choose the implementation ---- */
        cmpq    $512, %rbx
        jg      .Lsingle                /* wide histogram: single array */
        leaq    (%rbx,%rbx,4), %rax     /* 5*nbins  */
        shlq    $2, %rax                /* 20*nbins */
        cmpq    %rax, %rdx
        jb      .Lsingle                /* not enough data: single array */

        /* ============================================================
         * Four partial histograms (allocated on the stack)
         * ============================================================ */
        movq    %rbx, %r12
        shlq    $5, %r12                /* 4*nbins*8 = 32*nbins bytes */
        subq    %r12, %rsp
        movq    %rsp, %r12              /* P0 */
        leaq    (%r12,%rbx,8), %r13     /* P1 */
        leaq    (%r13,%rbx,8), %r14     /* P2 */
        leaq    (%r14,%rbx,8), %r15     /* P3 */

        /* zero all four partial arrays (they are contiguous) */
        movq    %r12, %rdi
        movq    %rbx, %rcx
        shlq    $2, %rcx                /* 4*nbins qwords */
        xorl    %eax, %eax
        rep     stosq

        movq    %rdx, %rax
        shrq    $3, %rax                /* groups of 8 elements */
        je      .Ltaila
        .p2align 4
.Lblocka:
        movq     0(%rsi), %rcx
        incq    (%r12,%rcx,8)
        movq     8(%rsi), %rcx
        incq    (%r13,%rcx,8)
        movq    16(%rsi), %rcx
        incq    (%r14,%rcx,8)
        movq    24(%rsi), %rcx
        incq    (%r15,%rcx,8)
        movq    32(%rsi), %rcx
        incq    (%r12,%rcx,8)
        movq    40(%rsi), %rcx
        incq    (%r13,%rcx,8)
        movq    48(%rsi), %rcx
        incq    (%r14,%rcx,8)
        movq    56(%rsi), %rcx
        incq    (%r15,%rcx,8)
        addq    $64, %rsi
        decq    %rax
        jnz     .Lblocka

.Ltaila:
        movq    %rdx, %rcx
        andq    $7, %rcx                /* n mod 8 */
        jz      .Lsum
.Ltailloopa:
        movq    (%rsi), %rax
        addq    $8, %rsi
        incq    (%r12,%rax,8)
        decq    %rcx
        jnz     .Ltailloopa

        /* hist[b] = P0[b] + P1[b] + P2[b] + P3[b] */
.Lsum:
        xorl    %ecx, %ecx
        .p2align 4
.Lsumloop:
        movq    (%r12,%rcx,8), %rax
        addq    (%r13,%rcx,8), %rax
        addq    (%r14,%rcx,8), %rax
        addq    (%r15,%rcx,8), %rax
        movq    %rax, (%rbp,%rcx,8)
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      .Lsumloop

        movq    %rbx, %rax
        shlq    $5, %rax
        addq    %rax, %rsp              /* release the partial arrays */
        jmp     .Ldone

        /* ============================================================
         * Single accumulator (hist)
         * ============================================================ */
.Lsingle:
        movq    %rdx, %rcx              /* rcx = n        */
        andq    $7, %rdx                /* rdx = n mod 8  */
        shrq    $3, %rcx                /* rcx = n / 8    */
        je      .Ltailb
        .p2align 4
.Lblockb:
        movq     0(%rsi), %rax
        incq    (%rbp,%rax,8)
        movq     8(%rsi), %rax
        incq    (%rbp,%rax,8)
        movq    16(%rsi), %rax
        incq    (%rbp,%rax,8)
        movq    24(%rsi), %rax
        incq    (%rbp,%rax,8)
        movq    32(%rsi), %rax
        incq    (%rbp,%rax,8)
        movq    40(%rsi), %rax
        incq    (%rbp,%rax,8)
        movq    48(%rsi), %rax
        incq    (%rbp,%rax,8)
        movq    56(%rsi), %rax
        incq    (%rbp,%rax,8)
        addq    $64, %rsi
        decq    %rcx
        jnz     .Lblockb

.Ltailb:
        testq   %rdx, %rdx
        jz      .Ldone
.Ltailloopb:
        movq    (%rsi), %rax
        addq    $8, %rsi
        incq    (%rbp,%rax,8)
        decq    %rdx
        jnz     .Ltailloopb

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   histogram,.-histogram

        .section .note.GNU-stack,"",@progbits
