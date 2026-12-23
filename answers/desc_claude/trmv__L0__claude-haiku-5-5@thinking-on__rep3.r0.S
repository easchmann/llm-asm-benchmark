/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Computes y[i] = sum_{j<=i} L[i*n+j] * x[j], accumulating in the
 * same left-to-right order as the reference C loop.
 *
 * Register use (no callee-saved registers are touched):
 *   r8  = i
 *   r9  = row stride in bytes (n*8)
 *   r10 = pointer to row i of L
 *   r11 = pointer into row i of L (inner loop)
 *   rax = pointer into x (inner loop)
 *   rsi = inner loop counter (i+1), reused after L is no longer needed
 *   xmm0 = accumulator, xmm1 = temporary product
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    test    %rdi, %rdi          # n <= 0 : nothing to do
    jle     3f

    mov     %rdi, %r9
    shl     $3, %r9             # r9 = n * sizeof(double)
    xor     %r8, %r8            # i = 0
    mov     %rsi, %r10          # r10 = L (row 0)

1:                              # outer loop over rows
    xorpd   %xmm0, %xmm0        # acc = 0.0
    mov     %r10, %r11          # Lp = &L[i*n]
    mov     %rdx, %rax          # xp = x
    lea     1(%r8), %rsi        # count = i + 1  (always >= 1)

2:                              # inner loop over j = 0..i
    movsd   (%r11), %xmm1
    mulsd   (%rax), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %r11
    add     $8, %rax
    dec     %rsi
    jnz     2b

    movsd   %xmm0, (%rcx,%r8,8) # y[i] = acc

    add     %r9, %r10           # advance to next row of L
    inc     %r8
    cmp     %rdi, %r8
    jb      1b

3:
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
