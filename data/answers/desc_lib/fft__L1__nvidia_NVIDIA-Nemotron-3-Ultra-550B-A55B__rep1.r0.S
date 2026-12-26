.globl fft
.type fft, @function
fft:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments (System V AMD64):
       RDI = n (long)
       RSI = tw (const double*)
       RDX = x (const double*)
       RCX = y (double*)
    */
    movq    %rdi, %rbx        /* RBX = n (keep for whole function) */
    movq    %rsi, %r12        /* R12 = tw base */
    movq    %rdx, %r13        /* R13 = x base */
    movq    %rcx, %r14        /* R14 = y base */

    /* ---------- Copy x -> y (2*n doubles = n complex numbers) ---------- */
    movq    %r13, %rdi        /* src = x */
    movq    %r14, %rsi        /* dst = y */
    movq    %rbx, %rcx        /* count = n (complex numbers) */
.Lcopy_loop:
    movupd  (%rdi), %xmm0     /* load 2 doubles (1 complex) */
    movupd  %xmm0, (%rsi)     /* store */
    addq    $16, %rdi         /* advance by 16 bytes */
    addq    $16, %rsi
    decq    %rcx
    jnz     .Lcopy_loop

    /* ---------- Bit-reversal permutation on y ---------- */
    /* Compute log2(n) */
    bsfq    %rbx, %r15        /* R15 = log2(n) */

    xorq    %r8, %r8          /* i = 0 */
    xorq    %r9, %r9          /* rev = 0 */
.Lbitrev_loop:
    cmpq    %r9, %r8
    jge     .Lbitrev_no_swap

    /* swap y[i] and y[rev] */
    movq    %r8, %rax
    salq    $4, %rax          /* i * 16 */
    movq    %r9, %rdx
    salq    $4, %rdx          /* rev * 16 */
    movupd  (%r14,%rax), %xmm0
    movupd  (%r14,%rdx), %xmm1
    movupd  %xmm1, (%r14,%rax)
    movupd  %xmm0, (%r14,%rdx)

.Lbitrev_no_swap:
    /* update rev for next i */
    movq    %rbx, %r10
    shrq    $1, %r10          /* mask = n/2 */
.Lbitrev_update:
    testq   %r10, %r9
    jz      .Lbitrev_exit_update
    xorq    %r10, %r9         /* rev ^= mask */
    shrq    $1, %r10          /* mask >>= 1 */
    jmp     .Lbitrev_update
.Lbitrev_exit_update:
    xorq    %r10, %r9         /* rev ^= mask (first zero bit) */

    incq    %r8               /* i++ */
    cmpq    %rbx, %r8
    jne     .Lbitrev_loop

    /* ---------- Iterative FFT (radix-2, decimation-in-time) ---------- */
    /* Reuse R15 for n_bytes = n * 16 */
    movq    %rbx, %r15
    salq    $4, %r15          /* R15 = n_bytes */

    movq    $32, %r8          /* len_bytes = 2 * 16 = 32 */
    movq    %rbx, %r10
    salq    $3, %r10          /* angle_step_bytes = (n/2) * 16 = n * 8 */

.Lfft_outer:
    movq    %r8, %r9
    shrq    $1, %r9           /* half_bytes = len_bytes / 2 */

    xorq    %r11, %r11        /* i_bytes = 0 */
.Lfft_block_loop:
    xorq    %rax, %rax        /* k_bytes = 0 */
    xorq    %rdx, %rdx        /* tw_idx_bytes = 0 */
.Lfft_inner_loop:
    /* idx1 = i_bytes + k_bytes */
    leaq    (%r11,%rax), %rdi
    /* idx2 = idx1 + half_bytes */
    leaq    (%rdi,%r9), %rsi

    /* Load y[idx1] -> xmm2, y[idx2] -> xmm1 */
    movupd  (%r14,%rdi), %xmm2
    movupd  (%r14,%rsi), %xmm1

    /* Load twiddle factor -> xmm0 */
    movupd  (%r12,%rdx), %xmm0

    /* Complex multiply: xmm1 = xmm1 * xmm0 */
    /* xmm1 = a = (a_re, a_im), xmm0 = b = (b_re, b_im) */
    movapd  %xmm0, %xmm3
    shufpd  $1, %xmm3, %xmm3          /* xmm3 = (b_im, b_re) */
    mulpd   %xmm0, %xmm4              /* xmm4 = (a_re*b_re, a_im*b_im) */
    mulpd   %xmm3, %xmm5              /* xmm5 = (a_re*b_im, a_im*b_re) */
    movapd  %xmm4, %xmm3
    shufpd  $1, %xmm3, %xmm3          /* xmm3 = (a_im*b_im, a_re*b_re) */
    subpd   %xmm3, %xmm4              /* xmm4 = (re, -re) where re = a_re*b_re - a_im*b_im */
    movapd  %xmm5, %xmm3
    shufpd  $1, %xmm3, %xmm3          /* xmm3 = (a_im*b_re, a_re*b_im) */
    addpd   %xmm3, %xmm5              /* xmm5 = (im, im) where im = a_re*b_im + a_im*b_re */
    shufpd  $0, %xmm5, %xmm4          /* xmm4 = (re, im) */
    movapd  %xmm4, %xmm1              /* xmm1 = result */

    /* Butterfly:
       u = y[idx1] (xmm2), v = xmm1
       y[idx1] = u + v
       y[idx2] = u - v
    */
    movapd  %xmm2, %xmm3
    addpd   %xmm1, %xmm3              /* xmm3 = u + v */
    subpd   %xmm1, %xmm2              /* xmm2 = u - v */

    /* Store results */
    movupd  %xmm3, (%r14,%rdi)
    movupd  %xmm2, (%r14,%rsi)

    /* Increment k_bytes and tw_idx_bytes */
    addq    $16, %rax                 /* k_bytes += 16 */
    addq    %r10, %rdx                /* tw_idx_bytes += angle_step_bytes */
    cmpq    %r9, %rax
    jne     .Lfft_inner_loop

    /* Next block */
    addq    %r8, %r11                 /* i_bytes += len_bytes */
    cmpq    %r15, %r11
    jne     .Lfft_block_loop

    /* Next stage */
    salq    $1, %r8                   /* len_bytes *= 2 */
    salq    $1, %r9                   /* half_bytes *= 2 (already done in next iter) */
    shrq    $1, %r10                  /* angle_step_bytes /= 2 */
    cmpq    %r15, %r8
    jbe     .Lfft_outer

    /* ---------- Epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
