/* void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative radix-2 decimation-in-time FFT.
 *   1. Bit-reversal copy: y[rev(i)] = x[i]   (x is only read)
 *   2. In-place butterflies on y for len = 2, 4, ..., n, using
 *      twiddle tw[j * (n/len)] = omega^(j*n/len).
 *
 * Register use (SysV):
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *   r8  = log2(n)                 r9  = len
 *   r10 = half = len/2            r11 = step = n/len
 *   r12 = block base (complex)    r13 = j
 *   r14 = twiddle byte offset     rax/rbx/rdx = byte offsets / temps
 * rbx, r12, r13, r14 are callee-saved and are preserved.
 */

    .text
    .globl fft
    .type  fft, @function

fft:
    push %rbx
    push %r12
    push %r13
    push %r14

    /* r8 = log2(n) */
    mov  %rdi, %rax
    xor  %r8d, %r8d
1:
    cmp  $1, %rax
    jbe  2f
    shr  $1, %rax
    inc  %r8
    jmp  1b
2:

    /* Bit-reversal permutation copy: y[rev(i)] = x[i] */
    xor  %r12d, %r12d
3:
    cmp  %rdi, %r12
    jae  6f

    mov  %r12, %rax            /* t = i */
    xor  %r9d, %r9d            /* r = 0 */
    mov  %r8, %r10             /* bit counter */
4:
    test %r10, %r10
    jz   5f
    shl  $1, %r9
    mov  %rax, %r14
    and  $1, %r14
    or   %r14, %r9
    shr  $1, %rax
    dec  %r10
    jmp  4b
5:
    mov  %r12, %r11
    shl  $4, %r11
    mov  (%rdx,%r11), %rax     /* x[i].re */
    mov  8(%rdx,%r11), %rbx    /* x[i].im */

    mov  %r9, %r11
    shl  $4, %r11
    mov  %rax, (%rcx,%r11)     /* y[rev(i)].re */
    mov  %rbx, 8(%rcx,%r11)    /* y[rev(i)].im */

    inc  %r12
    jmp  3b
6:

    /* Butterfly stages: len = 2 .. n */
    mov  $2, %r9               /* len  */
    mov  $1, %r10              /* half */
    mov  %rdi, %r11
    shr  $1, %r11              /* step = n/2 */
7:
    cmp  %rdi, %r9
    ja   14f                   /* len > n: done */

    xor  %r12d, %r12d          /* block base */
8:
    cmp  %rdi, %r12
    jae  13f                   /* no more blocks in this stage */

    xor  %r13d, %r13d          /* j = 0 */
    xor  %r14d, %r14d          /* twiddle byte offset = 0 */
9:
    cmp  %r10, %r13
    jae  12f                   /* j == half: block finished */

    /* rax = byte offset of top  = 16*(base + j)        */
    /* rbx = byte offset of bottom = 16*(base + j + half) */
    lea  (%r12,%r13), %rax
    shl  $4, %rax
    mov  %r10, %rbx
    shl  $4, %rbx
    add  %rax, %rbx

    /* w = (xmm2, xmm3) */
    movsd (%rsi,%r14), %xmm2
    movsd 8(%rsi,%r14), %xmm3

    /* a = (xmm0, xmm1) = y[bottom] */
    movsd (%rcx,%rbx), %xmm0
    movsd 8(%rcx,%rbx), %xmm1

    /* v = a * w */
    movapd %xmm0, %xmm4
    mulsd  %xmm2, %xmm4        /* a.re*w.re */
    movapd %xmm1, %xmm5
    mulsd  %xmm3, %xmm5        /* a.im*w.im */
    subsd  %xmm5, %xmm4        /* v.re = a.re*w.re - a.im*w.im */

    movapd %xmm0, %xmm6
    mulsd  %xmm3, %xmm6        /* a.re*w.im */
    movapd %xmm1, %xmm7
    mulsd  %xmm2, %xmm7        /* a.im*w.re */
    addsd  %xmm7, %xmm6        /* v.im = a.re*w.im + a.im*w.re */

    /* u = (xmm8, xmm9) = y[top] */
    movsd (%rcx,%rax), %xmm8
    movsd 8(%rcx,%rax), %xmm9

    /* y[top] = u + v */
    movapd %xmm8, %xmm10
    addsd  %xmm4, %xmm10
    movsd  %xmm10, (%rcx,%rax)
    movapd %xmm9, %xmm11
    addsd  %xmm6, %xmm11
    movsd  %xmm11, 8(%rcx,%rax)

    /* y[bottom] = u - v */
    subsd  %xmm4, %xmm8
    movsd  %xmm8, (%rcx,%rbx)
    subsd  %xmm6, %xmm9
    movsd  %xmm9, 8(%rcx,%rbx)

    /* advance twiddle offset by step*16 */
    mov  %r11, %rdx
    shl  $4, %rdx
    add  %rdx, %r14

    inc  %r13
    jmp  9b
12:
    add  %r9, %r12             /* base += len */
    jmp  8b
13:
    add  %r9, %r9             /* len  *= 2 */
    add  %r10, %r10           /* half *= 2 */
    shr  $1, %r11             /* step /= 2 */
    jmp  7b
14:
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
