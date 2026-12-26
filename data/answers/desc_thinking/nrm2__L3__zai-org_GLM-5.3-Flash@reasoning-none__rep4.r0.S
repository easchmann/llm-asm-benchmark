/* nrm2.S — double nrm2(long n, const double *x)
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * n -> %rdi, x -> %rsi, result (double) -> %xmm0.
 * SSE2 only (universal on x86-64), unaligned loads, no external calls.
 * Computes sqrt(sum x_i^2): four doubles vectorized per iteration,
 * leftovers handled one at a time.
 */
    .text
    .p2align 4
    .globl nrm2
    .type  nrm2, @function
nrm2:
    pxor    %xmm2, %xmm2        /* acc A: lane0+lane1 sum of squares     */
    pxor    %xmm3, %xmm3        /* acc B: lane2+lane3 sum of squares     */

    movq    %rdi, %rax
    shrq    $2, %rax            /* number of full 4-element blocks      */
    movl    %edi, %r8d
    andl    $3, %r8d            /* remainder count, 0..3                */

    testq   %rax, %rax
    je      .Lscalar

.Lloop4:
    movupd  (%rsi),  %xmm0      /* x[i+0], x[i+1]  */
    movupd  16(%rsi), %xmm1     /* x[i+2], x[i+3]  */
    mulpd   %xmm0, %xmm0        /* squares         */
    mulpd   %xmm1, %xmm1
    addpd   %xmm0, %xmm2
    addpd   %xmm1, %xmm3
    addq    $32, %rsi
    decq    %rax
    jne     .Lloop4

.Lscalar:
    testl   %r8d, %r8d
    je      .Lfin
.Lloop1:
    mulsd   (%rsi), %xmm2       /* accumulate x[i]^2 into low lane    */
    addq    $8, %rsi
    decl    %r8d
    jne     .Lloop1

.Lfin:
    addpd   %xmm3, %xmm2        /* combine the two accumulators       */
    movhlps %xmm2, %xmm0        /* xmm0 = high double of xmm2         */
    addsd   %xmm0, %xmm2        /* low = low + high                   */
    sqrtsd  %xmm2, %xmm0        /* xmm0 = sqrt(total)                 */
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
