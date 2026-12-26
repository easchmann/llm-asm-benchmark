/* call-id: 058306 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative radix-2 Cooley-Tukey DIT FFT.
 *
 * Step 1: copy x into y with bit-reversed index permutation.
 * Step 2: for len = 2, 4, 8, ..., n:
 *           half = len/2
 *           twiddle stride = n/len  (tw[m] = e^(-2 pi i m / n))
 *           for each block of len, for j in [0, half):
 *             u = y[i+j], v = y[i+j+half] * tw[j*stride]
 *             y[i+j]      = u + v
 *             y[i+j+half] = u - v
 *
 * Registers (System V):
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 */

    .text
    .globl  fft
    .type   fft, @function
fft:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* n == 1 -> just copy one complex number */
    cmpq    $1, %rdi
    jne     .Lgeneral

    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    jmp     .Ldone

.Lgeneral:
    /* ---------------------------------------------------------------
       Bit-reversal permutation copy: y[rev(j)] = x[j]
       Compute number of bits: lb = log2(n).
       Use an incremental reversed counter.
       --------------------------------------------------------------- */
    /* r8 = j (source index), r9 = rev (destination index) */
    xorq    %r8, %r8
    xorq    %r9, %r9
    movq    %rdi, %r10          /* r10 = n */

.Lbitrev_loop:
    /* copy complex x[j] -> y[rev] */
    movq    %r8, %rax
    shlq    $4, %rax            /* j*16 */
    movupd  (%rdx,%rax), %xmm0
    movq    %r9, %rax
    shlq    $4, %rax            /* rev*16 */
    movupd  %xmm0, (%rcx,%rax)

    incq    %r8
    cmpq    %r10, %r8
    jae     .Lbitrev_done

    /* increment reversed counter r9 with carry propagating from MSB:
         mask = n >> 1
         while (rev & mask) { rev ^= mask; mask >>= 1; }
         rev |= mask;
    */
    movq    %r10, %r11
    shrq    $1, %r11            /* mask = n/2 */
.Lrevinc:
    testq   %r11, %r9
    jz      .Lrevinc_set
    xorq    %r11, %r9
    shrq    $1, %r11
    jmp     .Lrevinc
.Lrevinc_set:
    orq     %r11, %r9
    jmp     .Lbitrev_loop

.Lbitrev_done:

    /* ---------------------------------------------------------------
       Butterfly stages.
       r12 = half (1, 2, 4, ... n/2)
       r13 = twiddle stride in complex elements = n / (2*half)
       --------------------------------------------------------------- */
    movq    $1, %r12
    movq    %rdi, %r13
    shrq    $1, %r13            /* stride = n/2 for half = 1 */

.Lstage_loop:
    /* len = 2*half ; loop over blocks: base i = 0, len, 2*len, ... */
    /* rbx = block base index (complex), step = 2*half */
    xorq    %rbx, %rbx
    movq    %r12, %r14
    addq    %r14, %r14          /* r14 = len = 2*half */

    /* byte stride of twiddle advance per j: r13*16 */
    movq    %r13, %r15
    shlq    $4, %r15            /* twiddle byte step */

.Lblock_loop:
    /* pointers:
         rbp = &y[(i)*2]        (lower half pointer, bytes)
         r11 = &y[(i+half)*2]   (upper half pointer, bytes)
         r10 = &tw[0]           (twiddle pointer, bytes)
       j counter in rax
    */
    movq    %rbx, %rbp
    shlq    $4, %rbp
    addq    %rcx, %rbp          /* lower ptr */
    movq    %r12, %r11
    shlq    $4, %r11
    addq    %rbp, %r11          /* upper ptr = lower + half*16 */
    movq    %rsi, %r10          /* twiddle ptr */

    xorq    %rax, %rax

    /* special-case half == 1: twiddle is 1 (tw[0]) -> plain butterfly,
       but using tw[0] is also fine and correct; keep generic path. */

.Lj_loop:
    /* v = y[i+j+half] * tw[j*stride]
         (a + bi)(c + di) = (ac - bd) + (ad + bc) i
       where a,b = upper real,imag ; c,d = twiddle real,imag
    */
    movsd   (%r11), %xmm0       /* a */
    movsd   8(%r11), %xmm1      /* b */
    movsd   (%r10), %xmm2       /* c */
    movsd   8(%r10), %xmm3      /* d */

    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4        /* a*c */
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5        /* b*d */
    subsd   %xmm5, %xmm4        /* vr = a*c - b*d */

    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6        /* a*d */
    movapd  %xmm1, %xmm7
    mulsd   %xmm2, %xmm7        /* b*c */
    addsd   %xmm7, %xmm6        /* vi = a*d + b*c */

    movsd   (%rbp), %xmm8       /* ur */
    movsd   8(%rbp), %xmm9      /* ui */

    movapd  %xmm8, %xmm10
    addsd   %xmm4, %xmm10       /* ur + vr */
    movapd  %xmm9, %xmm11
    addsd   %xmm6, %xmm11       /* ui + vi */
    subsd   %xmm4, %xmm8        /* ur - vr */
    subsd   %xmm6, %xmm9        /* ui - vi */

    movsd   %xmm10, (%rbp)
    movsd   %xmm11, 8(%rbp)
    movsd   %xmm8, (%r11)
    movsd   %xmm9, 8(%r11)

    addq    $16, %rbp
    addq    $16, %r11
    addq    %r15, %r10

    incq    %rax
    cmpq    %r12, %rax
    jb      .Lj_loop

    /* next block */
    addq    %r14, %rbx          /* i += len */
    cmpq    %rdi, %rbx
    jb      .Lblock_loop

    /* next stage */
    movq    %r14, %r12          /* half = len */
    shrq    $1, %r13            /* stride /= 2 */
    cmpq    %rdi, %r12
    jb      .Lstage_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
