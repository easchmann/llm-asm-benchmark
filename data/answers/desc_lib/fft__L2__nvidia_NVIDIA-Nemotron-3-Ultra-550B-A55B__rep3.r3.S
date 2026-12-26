/*
 * FFT implementation in x86-64 assembly (AT&T syntax)
 * Computes y_k = sum_{j=0}^{n-1} x_j * omega^{j*k} with omega = e^{-2πi/n}
 * using iterative Cooley-Tukey radix-2 FFT with precomputed twiddle factors.
 */

.section .text
.globl fft
.type fft, @function
fft:
    /* Prologue: save callee-saved registers and align stack */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments (System V AMD64):
     *   rdi = n (long)
     *   rsi = tw (const double*)
     *   rdx = x (const double*)
     *   rcx = y (double*)
     */
    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %r12        /* r12 = tw */
    movq    %rdx, %r13        /* r13 = x (input) */
    movq    %rcx, %r14        /* r14 = y (output) */

    /* Handle n = 1 as a special case */
    cmpq    $1, %rbx
    jne     n_gt_1
    vmovupd (%r13), %xmm0     /* load x[0], x[1] */
    vmovupd %xmm0, (%r14)     /* store to y[0], y[1] */
    jmp     done

n_gt_1:
    /* Compute log2(n) */
    movq    %rbx, %rax
    bsrq    %rax, %rbp        /* rbp = log2(n) */

    /* Bit-reversal permutation: copy x -> y in bit-reversed order */
    xorq    %r8, %r8          /* r8 = j (index) */
bitrev_loop:
    cmpq    %rbx, %r8
    jge     bitrev_done

    /* Compute rev = bit_reverse(j, log2_n) */
    movq    %r8, %r9          /* r9 = j (will be shifted) */
    xorq    %r10, %r10        /* r10 = rev = 0 */
    movq    %rbp, %rcx        /* rcx = lg = log2_n */
bitrev_inner:
    shlq    $1, %r10          /* rev <<= 1 */
    shrq    $1, %r9           /* j >>= 1, CF = LSB */
    adcq    $0, %r10          /* rev += CF */
    decq    %rcx
    jnz     bitrev_inner

    /* Byte offsets: j*16 and rev*16 */
    movq    %r8, %rax
    shlq    $4, %rax          /* rax = j * 16 */
    movq    %r10, %rdx
    shlq    $4, %rdx          /* rdx = rev * 16 */
    vmovupd (%r13, %rax), %xmm0
    vmovupd %xmm0, (%r14, %rdx)

    incq    %r8
    jmp     bitrev_loop
bitrev_done:

    /* Now y holds bit-reversed input. Perform iterative FFT in-place on y. */
    movq    $1, %r15          /* r15 = stage s = 1 */

stage_loop:
    cmpq    %rbp, %r15
    jg      stage_done

    /* m = 1 << s (number of complex elements per sub-FFT) */
    movl    %r15d, %ecx
    movq    $1, %rax
    shlq    %cl, %rax         /* rax = m */
    movq    %rax, %rcx        /* rcx = m */

    /* half_m = m >> 1 */
    movq    %rax, %r9
    shrq    $1, %r9           /* r9 = half_m */

    /* wlen = n >> s (twiddle factor stride in complex elements) */
    movq    %rbx, %rax
    shrq    %cl, %rax         /* rax = wlen */
    movq    %rax, %r10        /* r10 = wlen */

    /* Convert to byte strides */
    shlq    $4, %rcx          /* rcx = m_byte = m * 16 */
    shlq    $4, %r9           /* r9 = half_m_byte = half_m * 16 */
    shlq    $4, %r10          /* r10 = wlen_byte = wlen * 16 */

    /* k_byte loop: stride by m_byte */
    xorq    %r8, %r8          /* r8 = k_byte = 0 */

k_loop:
    /* n_byte = n * 16 */
    movq    %rbx, %rax
    shlq    $4, %rax          /* rax = n_byte */
    cmpq    %rax, %r8
    jge     k_done

    /* j_byte and tw_byte loops */
    xorq    %r11, %r11        /* r11 = j_byte = 0 */
    xorq    %rax, %rax        /* rax = tw_byte = 0 */

j_loop:
    cmpq    %r9, %r11         /* compare j_byte with half_m_byte */
    jge     j_done

    /* u_byte = k_byte + j_byte */
    leaq    (%r8, %r11), %rdx
    /* v_byte = u_byte + half_m_byte */
    leaq    (%rdx, %r9), %rsi

    /* Load u, v, twiddle factor */
    vmovupd (%r14, %rdx), %xmm4   /* u = y[u_idx] */
    vmovupd (%r14, %rsi), %xmm0   /* v = y[v_idx] */
    vmovupd (%r12, %rax), %xmm1   /* w = twiddle */

    /* Complex multiply: t = v * w
     * v = (vr, vi) in xmm0, w = (wr, wi) in xmm1
     * Result t = (vr*wr - vi*wi, vr*wi + vi*wr)
     */
    vmovapd %xmm0, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm2      /* xmm2 = (vi, vr) */
    vmulpd  %xmm0, %xmm1, %xmm0          /* xmm0 = (vr*wr, vi*wi) */
    vmulpd  %xmm2, %xmm1, %xmm2          /* xmm2 = (vi*wr, vr*wi) */

    /* Real part: vr*wr - vi*wi */
    vmovapd %xmm0, %xmm3
    vshufpd $1, %xmm3, %xmm3, %xmm3      /* xmm3 = (vi*wi, vr*wr) */
    vsubpd  %xmm3, %xmm0, %xmm0          /* xmm0 = (vr*wr - vi*wi, vi*wi - vr*wr) */

    /* Imag part: vr*wi + vi*wr */
    vmovapd %xmm2, %xmm3
    vshufpd $1, %xmm3, %xmm3, %xmm3      /* xmm3 = (vr*wi, vi*wr) */
    vaddpd  %xmm3, %xmm2, %xmm2          /* xmm2 = (vi*wr+vr*wi, vr*wi+vi*wr) */

    /* Combine: xmm0 has real in low, xmm2 has imag in low */
    vunpcklpd %xmm0, %xmm2, %xmm0        /* xmm0 = [real, imag] = t */

    /* Butterfly: u +/- t */
    vaddpd  %xmm0, %xmm4, %xmm5          /* u + t */
    vsubpd  %xmm0, %xmm4, %xmm4          /* u - t */

    /* Store results */
    vmovupd %xmm5, (%r14, %rdx)          /* y[u_idx] = u + t */
    vmovupd %xmm4, (%r14, %rsi)          /* y[v_idx] = u - t */

    /* Next j */
    addq    $16, %r11                    /* j_byte += 16 */
    addq    %r10, %rax                   /* tw_byte += wlen_byte */
    jmp     j_loop

j_done:
    addq    %rcx, %r8                    /* k_byte += m_byte */
    jmp     k_loop

k_done:
    incq    %r15                         /* next stage */
    jmp     stage_loop

stage_done:

done:
    /* Clean up AVX state */
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size fft, .-fft
