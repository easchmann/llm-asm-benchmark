/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 *   %rdi = n      (elements in data,   >= 1)
 *   %rsi = data   (values in [0, nbins-1])
 *   %rdx = nbins  (bins in hist,       >= 1)
 *   %rcx = hist   (output only; initial contents undefined)
 *
 * hist[data[i]]++ for all i; hist is zeroed first.
 *
 * Only caller-saved registers (rax, rcx, rdi, rsi, r8-r10) are modified,
 * so no callee-saved saves and no stack frame are required.
 * Pure assembly: no calls, no stack traffic, no AVX-512.
 */

    .text
    .p2align 4
    .globl histogram
    .type  histogram, @function
histogram:
    /* Keep n and the hist base in scratch (caller-saved) registers. */
    movq    %rdi, %r8            /* r8  = n (later reused as tail count) */
    movq    %rcx, %r10           /* r10 = hist base                      */

    /* ---- hist[0 .. nbins-1] = 0 --------------------------------------- */
    cld                          /* be independent of caller's DF        */
    movq    %rdx, %rcx           /* rcx = number of qwords to clear      */
    movq    %r10, %rdi           /* rdi = dest = hist                    */
    xorl    %eax, %eax
    rep stosq                    /* hist[i] = 0 for i in [0, nbins)      */

    /* ---- Split n into (n/4) full 4-element chunks plus (n%4) tail ----- */
    movq    %r8,  %rcx           /* rcx = n                              */
    shrq    $2,   %rcx           /* rcx = n / 4   (chunk count)          */
    andl    $3,   %r8d           /* r8  = n % 4   (tail count, 0..3)     */

    testq   %rcx, %rcx
    jz      .Ltail_setup

    .p2align 4
.Lloop4:
    movq    0(%rsi),  %rax
    incq    (%r10,%rax,8)        /* hist[data[i]]++                      */
    movq    8(%rsi),  %rax
    incq    (%r10,%rax,8)
    movq    16(%rsi), %rax
    incq    (%r10,%rax,8)
    movq    24(%rsi), %rax
    incq    (%r10,%rax,8)
    addq    $32, %rsi
    decq    %rcx
    jne     .Lloop4

.Ltail_setup:
    movl    %r8d, %ecx           /* rcx = remaining elements (0..3)      */
    testl   %ecx, %ecx
    jz      .Ldone
.Ltail:
    movq    (%rsi), %rax
    incq    (%r10,%rax,8)
    addq    $8,    %rsi
    decq    %rcx
    jne     .Ltail

.Ldone:
    ret
    .size histogram, .-histogram

/* Mark the stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
