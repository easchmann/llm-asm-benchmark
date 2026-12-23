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
    movq    %rdi, %rbx             /* n (elements) */
    movq    %rsi, %r12             /* tw base */
    movq    %rdx, %r14             /* x base (temporary) */
    movq    %rcx, %r13             /* y base */

    /* ---- Copy x -> y (2*n doubles = n complex numbers) ---- */
    movq    %r14, %rdi             /* src = x */
    movq    %r13, %rsi             /* dst = y */
    movq    %rbx, %rcx             /* count = n */
copy_loop:
    movdqu  (%rdi), %xmm0
    movdqu  %xmm0, (%rsi)
    addq    $16, %rdi
    addq    $16, %rsi
    decq    %rcx
    jnz     copy_loop

    /* ---- Bit-reversal permutation on y ---- */
    bsrq    %rbx, %r15             /* r15 = log2(n) (will be used as stage counter later) */

    xorq    %rdi, %rdi             /* i = 0 */
    xorq    %rsi, %rsi             /* rev = 0 */
bitrev_loop:
    cmpq    %rdi, %rsi
    jge     bitrev_no_swap

    /* swap y[i] and y[rev] */
    movq    %rdi, %rax
    shlq    $4, %rax               /* i*16 */
    addq    %r13, %rax             /* &y[i] */
    movq    %rsi, %rdx
    shlq    $4, %rdx               /* rev*16 */
    addq    %r13, %rdx             /* &y[rev] */
    movdqu  (%rax), %xmm0
    movdqu  (%rdx), %xmm1
    movdqu  %xmm1, (%rax)
    movdqu  %xmm0, (%rdx)

bitrev_no_swap:
    /* update rev for next i (bit-reverse increment) */
    movq    %rbx, %rdx
    shrq    $1, %rdx               /* mask = n/2 */
    movq    %rsi, %rax             /* rev */
update_rev_loop:
    testq   %rax, %rdx
    jz      update_rev_done
    xorq    %rdx, %rax
    shrq    $1, %rdx
    jmp     update_rev_loop
update_rev_done:
    xorq    %rdx, %rax
    movq    %rax, %rsi             /* new rev */
    incq    %rdi
    cmpq    %rdi, %rbx
    jl      bitrev_loop

    /* ---- FFT stages (radix-2 DIT) ---- */
    /* r15 = lg (stage counter, counts down) */
    movq    $32, %r8               /* butterfly_size16 = 2*16 */
    movq    $16, %r9               /* half16 = 1*16 */
    movq    %rbx, %r10
    shlq    $3, %r10               /* twiddle_stride16 = n*8 */
    movq    $1, %r11               /* half_elements = 1 */
    movq    %rbx, %r14
    shlq    $4, %r14               /* n16 = n*16 */

stage_loop:
    xorq    %rdi, %rdi             /* block_offset = 0 */
block_loop:
    leaq    (%r13, %rdi), %rdx     /* ptr1 = y + block_offset */
    leaq    (%rdx, %r9), %rcx      /* ptr2 = ptr1 + half16 */
    movq    %r12, %rsi             /* tw_ptr = tw base */
    xorq    %rax, %rax             /* k = 0 */
k_loop:
    /* Load a = y[block+k] */
    movsd   (%rdx), %xmm4          /* a_re */
    movsd   8(%rdx), %xmm5         /* a_im */
    /* Load b = y[block+k+half] */
    movsd   (%rcx), %xmm0          /* b_re */
    movsd   8(%rcx), %xmm1         /* b_im */
    /* Load w = tw[k * twiddle_stride] */
    movsd   (%rsi), %xmm2          /* w_re */
    movsd   8(%rsi), %xmm3         /* w_im */

    /* t = b * w */
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6           /* b_re * w_re */
    movapd  %xmm1, %xmm7
    mulsd   %xmm3, %xmm7           /* b_im * w_im */
    subsd   %xmm7, %xmm6           /* t_re = b_re*w_re - b_im*w_im */

    mulsd   %xmm3, %xmm0           /* b_re * w_im */
    mulsd   %xmm2, %xmm1           /* b_im * w_re */
    addsd   %xmm1, %xmm0           /* t_im = b_re*w_im + b_im*w_re */

    /* y1 = a + t, y2 = a - t */
    movapd  %xmm4, %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm4           /* y1_re */
    addsd   %xmm0, %xmm5           /* y1_im */
    subsd   %xmm6, %xmm7           /* y2_re */
    subsd   %xmm0, %xmm8           /* y2_im */

    /* Store results */
    movsd   %xmm4, (%rdx)
    movsd   %xmm5, 8(%rdx)
    movsd   %xmm7, (%rcx)
    movsd   %xmm8, 8(%rcx)

    /* Next k */
    addq    $16, %rdx
    addq    $16, %rcx
    addq    %r10, %rsi
    incq    %rax
    cmpq    %r11, %rax
    jl      k_loop

    /* Next block */
    addq    %r8, %rdi
    cmpq    %r14, %rdi
    jl      block_loop

    /* Next stage */
    shlq    $1, %r8
    shlq    $1, %r9
    shrq    $1, %r10
    shlq    $1, %r11
    decq    %r15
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
