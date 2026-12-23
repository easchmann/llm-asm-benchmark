/* FFT implementation for x86-64 (AVX2) using iterative Cooley-Tukey DIT */
/* void fft(long n, const double *tw, const double *x, double *y) */

.section .text
.globl fft
.type fft, @function
fft:
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    
    /* Quick return for n == 1 */
    cmpq    $1, %rdi
    jne     .L_fft_main

    /* n == 1: just copy the single complex number */
    vmovsd  (%rdx), %xmm0          /* x[0].re */
    vmovsd  8(%rdx), %xmm1         /* x[0].im */
    vmovsd  %xmm0, (%rcx)          /* y[0].re */
    vmovsd  %xmm1, 8(%rcx)         /* y[0].im */
    ret

.L_fft_main:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbx             /* rbx = n (complex elements) */
    movq    %rsi, %r12             /* r12 = tw base */
    movq    %rdx, %r14             /* r14 = x base */
    movq    %rcx, %r13             /* r13 = y base */

    /* ---- Copy x -> y (2*n doubles = n complex numbers, 16 bytes each) ---- */
    movq    %r14, %rdi             /* src = x */
    movq    %r13, %rsi             /* dst = y */
    movq    %rbx, %rcx             /* count = n */
    xorq    %rax, %rax
.L_copy_loop:
    vmovdqu (%rdi,%rax), %ymm0     /* load 2 complex numbers (4 doubles) */
    vmovdqu %ymm0, (%rsi,%rax)
    addq    $32, %rax
    subq    $2, %rcx
    jg      .L_copy_loop
    /* Handle odd n (though n is power of 2, so n >= 2 and even) */
    testq   %rcx, %rcx
    jz      .L_copy_done
    vmovdqu (%rdi,%rax), %xmm0
    vmovdqu %xmm0, (%rsi,%rax)
.L_copy_done:

    /* ---- Bit-reversal permutation on y ---- */
    /* Compute log2(n) in r15 */
    xorq    %r15, %r15             /* log2_n = 0 */
    movq    %rbx, %rax
    shrq    $1, %rax
.L_log2_loop:
    testq   %rax, %rax
    jz      .L_log2_done
    incq    %r15
    shrq    $1, %rax
    jmp     .L_log2_loop
.L_log2_done:

    /* Bit-reversal: for i from 0 to n-1, swap y[i] and y[rev(i)] if i < rev(i) */
    xorq    %rdi, %rdi             /* i = 0 */
    xorq    %rsi, %rsi             /* rev = 0 */
    movq    %rbx, %r8              /* n in r8 */
.L_bitrev_outer:
    cmpq    %rdi, %rsi
    jle     .L_bitrev_no_swap      /* swap only if i < rev */

    /* swap y[i] and y[rev] */
    movq    %rdi, %rax
    shlq    $4, %rax               /* i * 16 */
    addq    %r13, %rax             /* &y[i] */
    movq    %rsi, %rdx
    shlq    $4, %rdx               /* rev * 16 */
    addq    %r13, %rdx             /* &y[rev] */
    vmovdqu (%rax), %xmm0
    vmovdqu (%rdx), %xmm1
    vmovdqu %xmm1, (%rax)
    vmovdqu %xmm0, (%rdx)

.L_bitrev_no_swap:
    /* Bit-reverse increment: rev = bitrev_inc(rev, log2_n) */
    movq    %r8, %rdx
    shrq    $1, %rdx               /* bit = n/2 */
    movq    %rsi, %rax             /* rev */
.L_bitrev_update:
    testq   %rax, %rdx
    jz      .L_bitrev_update_done
    xorq    %rdx, %rax
    shrq    $1, %rdx
    jmp     .L_bitrev_update
.L_bitrev_update_done:
    xorq    %rdx, %rax
    movq    %rax, %rsi             /* new rev */
    incq    %rdi
    cmpq    %rdi, %r8
    jl      .L_bitrev_outer

    /* ---- FFT stages (radix-2 DIT) ---- */
    /* Stage s = 1 to log2_n */
    /* half_size = 1 << (s-1), butterfly_size = 2 * half_size = 1 << s */
    /* twiddle_step = n / butterfly_size = n >> s */
    
    movq    $1, %r14               /* half_size = 1 */
    movq    %r15, %rbp             /* stages remaining = log2_n */

.L_stage_loop:
    /* butterfly_size = 2 * half_size */
    movq    %r14, %r8
    shlq    $1, %r8                /* butterfly_size */

    /* twiddle_step = n / butterfly_size = n >> s */
    /* Since we track half_size = 1 << (s-1), s = log2(2*half_size) */
    /* twiddle_step = n / (2*half_size) = rbx / r8 */
    movq    %rbx, %rax
    xorq    %rdx, %rdx
    divq    %r8                    /* rax = twiddle_step */
    movq    %rax, %r10             /* twiddle_step */

    /* block loop: for block_start = 0; block_start < n; block_start += butterfly_size */
    xorq    %rdi, %rdi             /* block_start = 0 */
.L_block_loop:
    /* k loop: for k = 0; k < half_size; k++ */
    xorq    %rsi, %rsi             /* k = 0 */
.L_k_loop:
    /* ptr1 = y + (block_start + k) * 16 */
    leaq    (%rdi,%rsi), %rax
    shlq    $4, %rax
    addq    %r13, %rax
    movq    %rax, %r11             /* ptr1 */

    /* ptr2 = y + (block_start + k + half_size) * 16 */
    leaq    (%rdi,%rsi), %rax      /* block_start + k */
    addq    %r14, %rax             /* + half_size */
    shlq    $4, %rax               /* * 16 */
    addq    %r13, %rax             /* ptr2 in rax */

    /* twiddle index = k * twiddle_step */
    movq    %rsi, %rdx
    imulq   %r10, %rdx             /* k * twiddle_step */
    shlq    $4, %rdx               /* * 16 bytes per complex */
    addq    %r12, %rdx             /* tw + index */

    /* Load a = y[ptr1] (complex) */
    vmovsd  (%r11), %xmm4          /* a_re */
    vmovsd  8(%r11), %xmm5         /* a_im */

    /* Load b = y[ptr2] (complex) */
    vmovsd  (%rax), %xmm0          /* b_re */
    vmovsd  8(%rax), %xmm1         /* b_im */

    /* Load w = tw[twiddle_index] (complex) */
    vmovsd  (%rdx), %xmm2          /* w_re */
    vmovsd  8(%rdx), %xmm3         /* w_im */

    /* t = b * w (complex multiply) */
    /* t_re = b_re * w_re - b_im * w_im */
    vmovapd %xmm0, %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6    /* b_re * w_re */
    vmovapd %xmm1, %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7    /* b_im * w_im */
    vsubsd  %xmm7, %xmm6, %xmm6    /* t_re */

    /* t_im = b_re * w_im + b_im * w_re */
    vmulsd  %xmm3, %xmm0, %xmm0    /* b_re * w_im */
    vmulsd  %xmm2, %xmm1, %xmm1    /* b_im * w_re */
    vaddsd  %xmm1, %xmm0, %xmm0    /* t_im */

    /* y1 = a + t, y2 = a - t */
    vmovapd %xmm4, %xmm7           /* a_re copy */
    vmovapd %xmm5, %xmm8           /* a_im copy */
    vaddsd  %xmm6, %xmm4, %xmm4    /* y1_re = a_re + t_re */
    vaddsd  %xmm0, %xmm5, %xmm5    /* y1_im = a_im + t_im */
    vsubsd  %xmm6, %xmm7, %xmm7    /* y2_re = a_re - t_re */
    vsubsd  %xmm0, %xmm8, %xmm8    /* y2_im = a_im - t_im */

    /* Store results */
    vmovsd  %xmm4, (%r11)          /* y[ptr1].re = y1_re */
    vmovsd  %xmm5, 8(%r11)         /* y[ptr1].im = y1_im */
    vmovsd  %xmm7, (%rax)          /* y[ptr2].re = y2_re */
    vmovsd  %xmm8, 8(%rax)         /* y[ptr2].im = y2_im */

    /* Next k */
    incq    %rsi
    cmpq    %rsi, %r14
    jg      .L_k_loop

    /* Next block */
    addq    %r8, %rdi              /* block_start += butterfly_size */
    cmpq    %rdi, %rbx
    jg      .L_block_loop

    /* Next stage: half_size *= 2 */
    shlq    $1, %r14
    decq    %rbp
    jnz     .L_stage_loop

    /* ---- Restore registers and return ---- */
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size fft, .-fft
