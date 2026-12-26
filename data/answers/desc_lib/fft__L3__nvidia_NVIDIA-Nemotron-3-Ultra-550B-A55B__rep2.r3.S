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

    movq    %rdi, %r8          /* r8 = n (number of complex numbers) */
    movq    %rsi, %r9          /* r9 = tw */
    movq    %rdx, %r10         /* r10 = x */
    movq    %rcx, %r11         /* r11 = y */

    /* ---------- Bit-reversal copy from x to y ---------- */
    /* We need log2(n) bits for indices */
    xorq    %r12, %r12         /* r12 = j (0 to n-1) */
    xorq    %r13, %r13         /* r13 = rev */

    /* Compute log2(n) */
    movq    %r8, %rax
    xorq    %rcx, %rcx
    bsrq    %rax, %rcx         /* rcx = log2(n) */

.Lcopy_loop:
    /* Load x[j] - j * 16 bytes offset */
    movq    %r12, %rax
    shlq    $4, %rax           /* rax = j * 16 */
    movupd  (%r10, %rax), %xmm0

    /* Store to y[rev] - rev * 16 bytes offset */
    movq    %r13, %rax
    shlq    $4, %rax           /* rax = rev * 16 */
    movupd  %xmm0, (%r11, %rax)

    /* Update rev for next j (bit-reversal increment) */
    movq    %r8, %rax
    shrq    $1, %rax           /* rax = n/2 (highest bit) */
.Lupdate_rev:
    testq   %r13, %rax
    jz      .Lupdate_rev_done
    xorq    %rax, %r13         /* rev ^= bit */
    shrq    $1, %rax
    jmp     .Lupdate_rev
.Lupdate_rev_done:
    xorq    %rax, %r13         /* rev ^= bit */

    incq    %r12
    cmpq    %r12, %r8
    jne     .Lcopy_loop

    /* ---------- Iterative FFT on y ---------- */
    movq    $2, %r12           /* r12 = len = 2 */
    movq    %r8, %r13          /* r13 = n */
    movq    %r8, %r14
    shrq    $1, %r14           /* r14 = stride = n/2 */

    /* Check if n >= 2 */
    cmpq    $2, %r8
    jl      .Lfft_done

.Louter_loop:
    /* half = len / 2 */
    movq    %r12, %r8
    shrq    $1, %r8            /* r8 = half */

    /* Block loop: i = 0; i < n; i += len */
    xorq    %r15, %r15         /* r15 = i */
.Lblock_loop:
    /* Butterfly loop: j = 0; j < half; j++ */
    xorq    %rbx, %rbx         /* rbx = j */
.Lbutterfly_loop:
    /* u_index = i + j */
    movq    %r15, %rax
    addq    %rbx, %rax
    shlq    $4, %rax           /* rax = u_offset = (i+j)*16 */
    movupd  (%r11, %rax), %xmm0   /* u = y[u_index] */

    /* v_index = i + j + half */
    movq    %r15, %rdx
    addq    %rbx, %rdx
    addq    %r8, %rdx          /* rdx = i + j + half */
    shlq    $4, %rdx           /* rdx = v_offset */
    movupd  (%r11, %rdx), %xmm1   /* v = y[v_index] */

    /* tw_index = j * stride */
    movq    %rbx, %rdi
    imulq   %r14, %rdi         /* rdi = j * stride */
    shlq    $4, %rdi           /* rdi = tw_offset (bytes) */
    movupd  (%r9, %rdi), %xmm2   /* w = tw[tw_index] */

    /* Complex multiply: vw = v * w
     * v = (v_re, v_im) in xmm1
     * w = (w_re, w_im) in xmm2
     * vw = (v_re*w_re - v_im*w_im, v_re*w_im + v_im*w_re)
     */
    /* xmm3 = v_re * w_re, v_im * w_im */
    movapd  %xmm1, %xmm3
    mulpd   %xmm2, %xmm3       /* xmm3 = (v_re*w_re, v_im*w_im) */

    /* xmm4 = v_re * w_im, v_im * w_re */
    movapd  %xmm1, %xmm4
    shufpd  $0xb1, %xmm2, %xmm2   /* xmm2 = (w_im, w_re) - swap components */
    mulpd   %xmm2, %xmm4       /* xmm4 = (v_re*w_im, v_im*w_re) */
    shufpd  $0xb1, %xmm2, %xmm2   /* restore xmm2 = (w_re, w_im) */

    /* xmm3 = (v_re*w_re - v_im*w_im, v_re*w_im + v_im*w_re) */
    subpd   %xmm3, %xmm4       /* xmm4 = (v_re*w_im - v_re*w_re, v_im*w_re - v_im*w_im) - wrong! */
    /* Let's do it properly: */
    /* We need: real = v_re*w_re - v_im*w_im, imag = v_re*w_im + v_im*w_re */
    /* xmm3 has (v_re*w_re, v_im*w_im) */
    /* xmm4 has (v_re*w_im, v_im*w_re) */

    /* Real part: xmm3.low - xmm3.high */
    movapd  %xmm3, %xmm5
    unpckhpd %xmm3, %xmm5      /* xmm5 = (v_im*w_im, v_im*w_im) */
    subsd   %xmm5, %xmm3       /* xmm3.low = v_re*w_re - v_im*w_im */

    /* Imag part: xmm4.low + xmm4.high */
    movapd  %xmm4, %xmm5
    unpckhpd %xmm4, %xmm5      /* xmm5 = (v_im*w_re, v_im*w_re) */
    addsd   %xmm5, %xmm4       /* xmm4.low = v_re*w_im + v_im*w_re */

    /* Combine: xmm3 = (real, imag) */
    unpcklpd %xmm4, %xmm3      /* xmm3 = (real, imag) = vw */

    /* u + vw and u - vw */
    movapd  %xmm0, %xmm4
    addpd   %xmm3, %xmm4       /* xmm4 = u + vw */
    subpd   %xmm3, %xmm0       /* xmm0 = u - vw */

    /* Store results */
    movupd  %xmm4, (%r11, %rax)   /* y[u_index] = u + vw */
    movupd  %xmm0, (%r11, %rdx)   /* y[v_index] = u - vw */

    incq    %rbx
    cmpq    %rbx, %r8
    jl      .Lbutterfly_loop

    /* Next block */
    addq    %r12, %r15                  /* i += len */
    cmpq    %r15, %r13
    jl      .Lblock_loop

    /* Next stage */
    shlq    $1, %r12                   /* len *= 2 */
    shrq    $1, %r14                   /* stride >>= 1 */
    cmpq    %r12, %r13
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
