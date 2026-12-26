/*
 * FFT implementation in x86-64 assembly (AT&T syntax)
 * Computes the unnormalized DFT of n complex numbers (n power of 2).
 * Uses iterative decimation-in-time (DIT) with bit-reversal permutation.
 * Requires SSE2 instructions.
 */

.section .text
.globl fft
.type fft, @function

fft:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   rdi = n (long)
     *   rsi = tw (const double*)
     *   rdx = x (const double*)
     *   rcx = y (double*)
     */

    /* ---------- Bit-reversal copy from x to y ---------- */
    movq    %rdi, %r8          /* r8 = n */
    movq    %r8, %r9
    shrq    $1, %r9            /* r9 = n/2 (initial bit) */
    xorq    %r10, %r10         /* r10 = rev = 0 */
    xorq    %r11, %r11         /* r11 = j = 0 */

.Lcopy_loop:
    /* Load x[j] */
    movq    %r11, %rax
    shlq    $4, %rax           /* rax = j * 16 */
    movupd  (%rdx, %rax), %xmm0

    /* Store to y[rev] */
    movq    %r10, %rax
    shlq    $4, %rax           /* rax = rev * 16 */
    movupd  %xmm0, (%rcx, %rax)

    /* Update rev for next j */
    movq    %r9, %rdi          /* rdi = bit = n/2 */
.Lupdate_rev_loop:
    testq   %r10, %rdi
    jz      .Lupdate_rev_exit
    xorq    %rdi, %r10         /* rev ^= bit */
    shrq    $1, %rdi           /* bit >>= 1 */
    jmp     .Lupdate_rev_loop
.Lupdate_rev_exit:
    xorq    %rdi, %r10         /* rev ^= bit */

    incq    %r11
    cmpq    %r11, %r8
    jl      .Lcopy_loop

    /* ---------- Iterative FFT on y ---------- */
    movq    %rcx, %rbx         /* rbx = y_base */
    movq    %rsi, %r12         /* r12 = tw_base */
    movq    %r8, %r13          /* r13 = n */
    movq    $2, %r14           /* r14 = len = 2 */
    movq    %r9, %r15          /* r15 = stride = n/2 */

    /* Check if we should enter the outer loop at all (n >= 2) */
    cmpq    %r14, %r13
    jl      .Lfft_done         /* if n < 2, skip FFT loops */

.Louter_loop:
    /* half = len / 2 */
    movq    %r14, %r8
    shrq    $1, %r8            /* r8 = half */

    /* Block loop: i = 0; i < n; i += len */
    xorq    %r9, %r9           /* r9 = i */
.Lblock_loop:
    /* Butterfly loop: j = 0; j < half; j++ */
    xorq    %r10, %r10         /* r10 = j */
.Lbutterfly_loop:
    /* u_index = i + j */
    movq    %r9, %rax
    addq    %r10, %rax
    shlq    $4, %rax           /* rax = u_offset = (i+j)*16 */
    movupd  (%rbx, %rax), %xmm0   /* u = y[u_index] */

    /* v_index = i + j + half */
    movq    %r9, %rdx
    addq    %r10, %rdx
    addq    %r8, %rdx          /* rdx = i + j + half */
    shlq    $4, %rdx           /* rdx = v_offset */
    movupd  (%rbx, %rdx), %xmm1   /* v = y[v_index] */

    /* tw_index = j * stride */
    movq    %r10, %rdi
    imulq   %r15, %rdi         /* rdi = j * stride */
    shlq    $4, %rdi           /* rdi = tw_offset */
    movupd  (%r12, %rdi), %xmm2   /* w = tw[tw_index] */

    /* Complex multiply: vw = v * w
     * v = (v_re, v_im) in xmm1
     * w = (w_re, w_im) in xmm2
     * Result in xmm3 = (v_re*w_re - v_im*w_im, v_re*w_im + v_im*w_re)
     */
    movapd  %xmm1, %xmm3
    mulpd   %xmm2, %xmm3               /* xmm3 = (v_re*w_re, v_im*w_im) = (a, b) */
    movapd  %xmm2, %xmm4
    shufpd  $1, %xmm4, %xmm4           /* xmm4 = (w_im, w_re) */
    mulpd   %xmm1, %xmm4               /* xmm4 = (v_re*w_im, v_im*w_re) = (c, d) */

    /* xmm3 = (a, b) */
    /* xmm4 = (c, d) */
    /* Compute a - b in xmm3.low */
    movapd  %xmm3, %xmm5
    unpckhpd %xmm3, %xmm5              /* xmm5 = (b, b) */
    subsd   %xmm5, %xmm3               /* xmm3.low = a - b */

    /* Compute c + d in xmm4.low */
    movapd  %xmm4, %xmm5
    unpckhpd %xmm4, %xmm5              /* xmm5 = (d, d) */
    addsd   %xmm5, %xmm4               /* xmm4.low = c + d */

    /* Combine: xmm3 = (a-b, c+d) */
    unpcklpd %xmm3, %xmm4              /* xmm4 = (a-b, c+d) */
    movapd  %xmm4, %xmm3               /* xmm3 = vw */

    /* u + vw and u - vw */
    movapd  %xmm0, %xmm4
    addpd   %xmm3, %xmm4               /* xmm4 = u + vw */
    subpd   %xmm3, %xmm0               /* xmm0 = u - vw */

    /* Store results */
    movupd  %xmm4, (%rbx, %rax)        /* y[u_index] = u + vw */
    movupd  %xmm0, (%rbx, %rdx)        /* y[v_index] = u - vw */

    incq    %r10
    cmpq    %r10, %r8
    jl      .Lbutterfly_loop

    /* Next block */
    addq    %r14, %r9                  /* i += len */
    cmpq    %r9, %r13
    jl      .Lblock_loop

    /* Next stage */
    shlq    $1, %r14                   /* len *= 2 */
    shrq    $1, %r15                   /* stride >>= 1 */
    cmpq    %r14, %r13
    jge     .Louter_loop               /* while len <= n */

.Lfft_done:
    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
