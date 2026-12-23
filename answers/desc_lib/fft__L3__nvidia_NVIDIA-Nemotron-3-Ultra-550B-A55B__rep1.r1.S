/* 
 * FFT implementation in x86-64 assembly (AT&T syntax)
 * Computes the DFT of n complex numbers (interleaved doubles) using the
 * iterative Cooley-Tukey algorithm with bit-reversal permutation.
 * Twiddle factors are provided in the array tw.
 * Uses SSE2 scalar instructions for complex arithmetic.
 */

.section .text
.align 16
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

    /* Arguments (System V AMD64):
     *   rdi = n (long)
     *   rsi = tw (const double *)
     *   rdx = x (const double *)
     *   rcx = y (double *)
     */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r14        /* r14 = tw base */
    movq    %rcx, %r15        /* r15 = y base */
    /* rdx = x base */

    /* Special case n == 1: just copy the single complex number */
    cmpq    $1, %r12
    je      .n_eq_1

    /* ------------------------------------------------------------
     * Copy x to y (2*n doubles = n complex numbers, 16 bytes each)
     * ------------------------------------------------------------ */
    movq    %rdx, %rax        /* src = x */
    movq    %r15, %rcx        /* dst = y */
    movq    %r12, %rdi        /* count = n */
.copy_loop:
    movupd  (%rax), %xmm0
    movupd  %xmm0, (%rcx)
    addq    $16, %rax
    addq    $16, %rcx
    decq    %rdi
    jne     .copy_loop

    /* ------------------------------------------------------------
     * Bit-reversal permutation on y (in-place)
     * Standard algorithm: for i = 0 .. n-1, compute rev(i) and swap if i < rev.
     * ------------------------------------------------------------ */
    xorq    %rbx, %rbx        /* rev = 0 */
    xorq    %rbp, %rbp        /* i = 0 */
.bitrev_loop:
    /* At loop entry, rev holds bit-reversal of i */
    cmpq    %rbp, %rbx
    jge     .no_swap          /* if i >= rev, no swap */

    /* Swap y[i] and y[rev] (each complex is 16 bytes) */
    movq    %rbp, %rax
    shlq    $4, %rax          /* rax = i * 16 */
    movq    %rbx, %rcx
    shlq    $4, %rcx          /* rcx = rev * 16 */
    movupd  (%r15,%rax), %xmm0
    movupd  (%r15,%rcx), %xmm1
    movupd  %xmm1, (%r15,%rax)
    movupd  %xmm0, (%r15,%rcx)

.no_swap:
    /* Update rev for next i: standard bit-reversal increment */
    movq    %r12, %rax
    shrq    $1, %rax          /* bit = n/2 */
.bitrev_inner:
    testq   %rax, %rbx
    jz      .bitrev_done_inner
    xorq    %rax, %rbx
    shrq    $1, %rax
    jmp     .bitrev_inner
.bitrev_done_inner:
    xorq    %rax, %rbx        /* rev ^= bit */

    incq    %rbp              /* i++ */
    cmpq    %r12, %rbp
    jne     .bitrev_loop

    /* ------------------------------------------------------------
     * FFT stages (iterative decimation-in-time)
     * ------------------------------------------------------------ */
    /* Compute log2(n) */
    bsrq    %r12, %r13        /* r13 = log2_n */

    /* Initialize stage parameters:
     *   half_m = 1
     *   stride = n/2
     *   stride_bytes = stride * 16
     */
    movq    $1, %r8           /* half_m */
    movq    %r12, %r9
    shrq    $1, %r9           /* stride = n/2 */
    movq    %r9, %rbp
    shlq    $4, %rbp          /* stride_bytes = stride * 16 */

    movq    $1, %rbx          /* stage counter s = 1 */
.stage_loop:
    /* m = 2 * half_m */
    movq    %r8, %rcx
    shlq    $1, %rcx          /* rcx = m */

    /* Block loop: block_start = 0, m, 2m, ... */
    xorq    %r10, %r10        /* block_start = 0 */
.block_loop:
    /* Twiddle pointer reset for each block */
    movq    %r14, %rsi        /* tw_ptr = tw_base */
    xorq    %r11, %r11        /* k = 0 */
.inner_loop:
    /* u_ptr = y + (block_start + k) * 16 */
    movq    %r10, %rax
    addq    %r11, %rax
    shlq    $4, %rax
    movq    %r15, %rdi
    addq    %rax, %rdi        /* rdi = u_ptr */

    /* v_ptr = y + (block_start + k + half_m) * 16 */
    movq    %r10, %rax
    addq    %r11, %rax
    addq    %r8, %rax
    shlq    $4, %rax
    movq    %r15, %rdx
    addq    %rax, %rdx        /* rdx = v_ptr */

    /* Load u = (u_re, u_im) */
    movsd   (%rdi), %xmm0     /* u_re */
    movsd   8(%rdi), %xmm1    /* u_im */

    /* Load v = (v_re, v_im) */
    movsd   (%rdx), %xmm2     /* v_re */
    movsd   8(%rdx), %xmm3    /* v_im */

    /* Load w = (w_re, w_im) */
    movsd   (%rsi), %xmm4     /* w_re */
    movsd   8(%rsi), %xmm5    /* w_im */

    /* Complex multiply: v * w = (v_re*w_re - v_im*w_im, v_re*w_im + v_im*w_re) */
    movapd  %xmm2, %xmm6      /* v_re */
    mulsd   %xmm4, %xmm6      /* v_re * w_re */
    movapd  %xmm3, %xmm7      /* v_im */
    mulsd   %xmm5, %xmm7      /* v_im * w_im */
    subsd   %xmm7, %xmm6      /* real part in xmm6 */

    movapd  %xmm2, %xmm7      /* v_re */
    mulsd   %xmm5, %xmm7      /* v_re * w_im */
    movapd  %xmm3, %xmm8      /* v_im */
    mulsd   %xmm4, %xmm8      /* v_im * w_re */
    addsd   %xmm8, %xmm7      /* imag part in xmm7 */

    /* u + v*w -> new u */
    movapd  %xmm0, %xmm8
    addsd   %xmm6, %xmm8
    movapd  %xmm1, %xmm9
    addsd   %xmm7, %xmm9
    movsd   %xmm8, (%rdi)
    movsd   %xmm9, 8(%rdi)

    /* u - v*w -> new v */
    movapd  %xmm0, %xmm8
    subsd   %xmm6, %xmm8
    movapd  %xmm1, %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)

    /* Advance twiddle pointer */
    addq    %rbp, %rsi        /* tw_ptr += stride_bytes */

    /* Next k */
    incq    %r11
    cmpq    %r8, %r11
    jne     .inner_loop

    /* Next block */
    addq    %rcx, %r10        /* block_start += m */
    cmpq    %r12, %r10
    jne     .block_loop

    /* Prepare next stage: half_m *= 2, stride /= 2, stride_bytes /= 2 */
    shlq    $1, %r8
    shrq    $1, %r9
    shrq    $1, %rbp

    incq    %rbx
    cmpq    %r13, %rbx
    jle     .stage_loop

    jmp     .end

.n_eq_1:
    /* n == 1: copy the single complex number from x to y */
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%r15)

.end:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
