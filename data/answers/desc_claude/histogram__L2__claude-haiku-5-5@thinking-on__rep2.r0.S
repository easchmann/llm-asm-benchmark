/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Zeroes hist[0..nbins-1], then for each i in [0, n) increments
 * hist[data[i]]. Uses only general-purpose integer instructions and
 * clobbers only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11).
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Keep arguments in caller-saved registers we control. */
    movq    %rdi, %r8               /* r8  = n                 */
    movq    %rsi, %r9               /* r9  = data              */
    movq    %rdx, %r10              /* r10 = nbins (unused later) */
    movq    %rcx, %r11              /* r11 = hist              */

    /* Zero hist[0..nbins-1] with rep stosq (DF is clear by ABI). */
    movq    %rcx, %rdi              /* rdi = hist               */
    movq    %rdx, %rcx              /* rcx = nbins              */
    xorl    %eax, %eax              /* rax = 0                  */
    rep stosq

    /* Main loop, unrolled by 4: process i..i+3 while i < n-3. */
    xorl    %eax, %eax              /* rax = i = 0              */
    movq    %r8, %rsi
    subq    $3, %rsi                /* rsi = n - 3              */
    jmp     .Lquad_check

.Lquad:
    movq    (%r9,%rax,8), %rdx
    addq    $1, (%r11,%rdx,8)
    movq    8(%r9,%rax,8), %rdx
    addq    $1, (%r11,%rdx,8)
    movq    16(%r9,%rax,8), %rdx
    addq    $1, (%r11,%rdx,8)
    movq    24(%r9,%rax,8), %rdx
    addq    $1, (%r11,%rdx,8)
    addq    $4, %rax

.Lquad_check:
    cmpq    %rsi, %rax              /* signed: safe for n < 3 */
    jl      .Lquad

    /* Tail: process remaining 0..3 elements. */
.Ltail:
    cmpq    %r8, %rax
    jge     .Ldone
    movq    (%r9,%rax,8), %rdx
    addq    $1, (%r11,%rdx,8)
    incq    %rax
    jmp     .Ltail

.Ldone:
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
