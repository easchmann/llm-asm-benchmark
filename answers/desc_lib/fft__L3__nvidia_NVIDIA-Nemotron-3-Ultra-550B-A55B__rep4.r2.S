/* FFT implementation for x86-64 (AVX2/SSE2) using iterative Cooley-Tukey DIT */
/* void fft(long n, const double *tw, const double *x, double *y) */

.section .text
.globl fft
.type fft, @function
fft:
    /* Quick return for n == 1 */
    cmpq    $1, %rdi
    jne     fft_main

    /* n == 1: just copy the single complex number */
    movsd   (%rdx), %xmm0          /* x[0].re */
    movsd   8(%rdx), %xmm1         /* x[0].im */
    movsd   %xmm0, (%rcx)          /* y[0].re */
    movsd   %xmm1, 8(%rcx)         /* y[0].im */
    ret

fft_main:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    movq    %rdi, %rbx             /* n (number of complex elements) */
    movq    %rsi, %r12             /* tw base */
    movq    %rdx, %r14             /* x base */
    movq    %rcx, %r13             /* y base */

    /* ---- Copy x -> y (2*n doubles = n complex numbers) ---- */
    movq    %r14, %rdi             /* src = x */
    movq    %r13, %rsi             /* dst = y */
    movq    %rbx, %rcx             /* count = n complex numbers = n * 16 bytes */
copy_loop:
    movdqu  (%rdi), %xmm0
    movdqu  %xmm0, (%rsi)
    addq    $16, %rdi
    addq    $16, %rsi
    decq    %rcx
    jnz     copy_loop

    /* ---- Bit-reversal permutation on y ---- */
    /* Compute log2(n) */
    xorq    %r15, %r15             /* log2_n = 0 */
    movq    %rbx, %rax
    shrq    $1, %rax
log2_loop:
    testq   %rax, %rax
    jz      log2_done
    incq    %r15
    shrq    $1, %rax
    jmp     log2_loop
log2_done:

    /* Bit-reversal: for i from 0 to n-1, swap y[i] and y[rev(i)] if i < rev(i) */
    xorq    %rdi, %rdi             /* i = 0 */
    xorq    %rsi, %rsi             /* rev = 0 */
bitrev_outer:
    cmpq    %rdi, %rsi
    jle     bitrev_no_swap         /* swap only if i < rev */

    /* swap y[i] and y[rev] */
    movq    %rdi, %rax
    shlq    $4, %rax               /* i * 16 */
    addq    %r13, %rax             /* &y[i] */
    movq    %rsi, %rdx
    shlq    $4, %rdx               /* rev * 16 */
    addq    %r13, %rdx             /* &y[rev] */
    movdqu  (%rax), %xmm0
    movdqu  (%rdx), %xmm1
    movdqu  %xmm1, (%rax)
    movdqu  %xmm0, (%rdx)

bitrev_no_swap:
    /* Update rev for next i (bit-reverse increment) */
    movq    %rbx, %rdx
    shrq    $1, %rdx               /* bit = n/2 */
    movq    %rsi, %rax             /* rev */
bitrev_update:
    testq   %rax, %rdx
    jz      bitrev_update_done
    xorq    %rdx, %rax
    shrq    $1, %rdx
    jmp     bitrev_update
bitrev_update_done:
    xorq    %rdx, %rax
    movq    %rax, %rsi             /* new rev */
    incq    %rdi
    cmpq    %rdi, %rbx
    jl      bitrev_outer

    /* ---- FFT stages (radix-2 DIT) ---- */
    /* Stage s = 1 to log2_n */
    movq    $1, %r14               /* half_size = 1 */
    movq    %r15, %rbp             /* stages remaining = log2_n */

stage_loop:
    /* butterfly_size = 2 * half_size */
    movq    %r14, %r8
    shlq    $1, %r8                /* butterfly_size */

    /* twiddle_step = n / butterfly_size */
    movq    %rbx, %rax
    xorq    %rdx, %rdx
    divq    %r8                    /* rax = n / butterfly_size = twiddle_step */
    movq    %rax, %r10             /* twiddle_step */

    /* block loop: for block_start = 0; block_start < n; block_start += butterfly_size */
    xorq    %rdi, %rdi             /* block_start = 0 */
block_loop:
    /* k loop: for k = 0; k < half_size; k++ */
    xorq    %rsi, %rsi             /* k = 0 */
k_loop:
    /* ptr1 = y + (block_start + k) * 16 */
    movq    %rdi, %rax
    addq    %rsi, %rax
    shlq    $4, %rax
    addq    %r13, %rax
    movq    %rax, %r11             /* ptr1 */

    /* ptr2 = y + (block_start + k + half_size) * 16 */
    movq    %rdi, %rax
    addq    %rsi, %rax
    addq    %r14, %rax
    shlq    $4, %rax
    addq    %r13, %rax
    /* ptr2 now in %rax */

    /* twiddle index = k * twiddle_step */
    movq    %rsi, %rdx
    imulq   %r10, %rdx             /* k * twiddle_step */
    shlq    $4, %rdx               /* * 16 bytes per complex */
    addq    %r12, %rdx             /* tw + index */

    /* Load a = y[ptr1] */
    movsd   (%r11), %xmm4          /* a_re */
    movsd   8(%r11), %xmm5         /* a_im */

    /* Load b = y[ptr2] */
    movsd   (%rax), %xmm0          /* b_re */
    movsd   8(%rax), %xmm1         /* b_im */

    /* Load w = tw[twiddle_index] */
    movsd   (%rdx), %xmm2          /* w_re */
    movsd   8(%rdx), %xmm3         /* w_im */

    /* t = b * w (complex multiply) */
    /* t_re = b_re * w_re - b_im * w_im */
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6           /* b_re * w_re */
    movapd  %xmm1, %xmm7
    mulsd   %xmm3, %xmm7           /* b_im * w_im */
    subsd   %xmm7, %xmm6           /* t_re */

    /* t_im = b_re * w_im + b_im * w_re */
    mulsd   %xmm3, %xmm0           /* b_re * w_im */
    mulsd   %xmm2, %xmm1           /* b_im * w_re */
    addsd   %xmm1, %xmm0           /* t_im */

    /* y1 = a + t, y2 = a - t */
    movapd  %xmm4, %xmm7           /* a_re copy */
    movapd  %xmm5, %xmm8           /* a_im copy */
    addsd   %xmm6, %xmm4           /* y1_re = a_re + t_re */
    addsd   %xmm0, %xmm5           /* y1_im = a_im + t_im */
    subsd   %xmm6, %xmm7           /* y2_re = a_re - t_re */
    subsd   %xmm0, %xmm8           /* y2_im = a_im - t_im */

    /* Store results */
    movsd   %xmm4, (%r11)          /* y[ptr1].re = y1_re */
    movsd   %xmm5, 8(%r11)         /* y[ptr1].im = y1_im */
    movsd   %xmm7, (%rax)          /* y[ptr2].re = y2_re */
    movsd   %xmm8, 8(%rax)         /* y[ptr2].im = y2_im */

    /* Next k */
    incq    %rsi
    cmpq    %rsi, %r14
    jg      k_loop

    /* Next block */
    addq    %r8, %rdi              /* block_start += butterfly_size */
    cmpq    %rdi, %rbx
    jg      block_loop

    /* Next stage: half_size *= 2 */
    shlq    $1, %r14
    decq    %rbp
    jnz     stage_loop

    /* ---- Restore registers and return ---- */
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size fft, .-fft
