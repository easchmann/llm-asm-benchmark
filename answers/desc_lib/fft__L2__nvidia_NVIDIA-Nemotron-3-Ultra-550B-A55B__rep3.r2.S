/*
 * FFT implementation in x86-64 assembly (AT&T syntax)
 * Computes y_k = sum_{j=0}^{n-1} x_j * omega^{j*k} with omega = e^{-2πi/n}
 * using iterative Cooley-Tukey radix-2 FFT with precomputed twiddle factors.
 */

.section .text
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
     *   rdi = n (long)
     *   rsi = tw (const double*)
     *   rdx = x (const double*)
     *   rcx = y (double*)
     */
    movq    %rdi, %rbx        /* rbx = n (count) */
    movq    %rsi, %r12        /* r12 = tw */
    movq    %rdx, %r14        /* r14 = x (input) */
    movq    %rcx, %r13        /* r13 = y (output) */

    /* Handle n = 1 as a special case */
    cmpq    $1, %rbx
    jne     n_gt_1
    vmovupd (%r14), %xmm0     /* load x[0], x[1] */
    vmovupd %xmm0, (%r13)     /* store to y[0], y[1] */
    jmp     done

n_gt_1:
    /* Compute n_byte = n * 16 (size in bytes) */
    movq    %rbx, %rdi
    shlq    $4, %rdi          /* rdi = n_byte */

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
    testq   %rcx, %rcx
    jz      bitrev_copy       /* lg >= 1 here, but keep safe */
bitrev_inner:
    shlq    $1, %r10          /* rev <<= 1 */
    shrq    $1, %r9           /* j >>= 1, CF = LSB */
    adcq    $0, %r10          /* rev += CF */
    decq    %rcx
    jnz     bitrev_inner

bitrev_copy:
    /* Byte offsets: j*16 and rev*16 */
    movq    %r8, %rax
    shlq    $4, %rax          /* rax = j * 16 */
    movq    %r10, %rdx
    shlq    $4, %rdx          /* rdx = rev * 16 */
    vmovupd (%r14, %rax), %xmm0
    vmovupd %xmm0, (%r13, %rdx)

    incq    %r8
    jmp     bitrev_loop
bitrev_done:

    /* Now y holds bit-reversed input. Perform iterative FFT in-place on y. */
    movq    $1, %r15          /* r15 = stage s = 1 */

stage_loop:
    cmpq    %rbp, %r15
    jg      stage_done

    /* Compute m_byte = 16 << s */
    movl    %r15d, %ecx       /* cl = s */
    movq    $16, %rax
    shlq    %cl, %rax         /* rax = m_byte = 16 * (1 << s) */
    movq    %rax, %rcx        /* rcx = m_byte */

    /* half_m_byte = m_byte >> 1 */
    movq    %rax, %r9
    shrq    $1, %r9           /* r9 = half_m_byte */

    /* wlen_byte = (n >> s) * 16 */
    movq    %rbx, %rax
    shrq    %cl, %rax         /* rax = n >> s = wlen */
    shlq    $4, %rax          /* rax = wlen_byte */
    movq    %rax, %r10        /* r10 = wlen_byte */

    /* k_byte loop */
    xorq    %r8, %r8          /* r8 = k_byte = 0 */

k_loop:
    cmpq    %rdi, %r8         /* compare k_byte with n_byte */
    jge     k_done

    /* j_byte and tw_byte loops */
    xorq    %r11, %r11        /* r11 = j_byte = 0 */
    xorq    %r14, %r14        /* r14 = tw_byte = 0 (r14 was x, no longer needed) */

j_loop:
    cmpq    %r9, %r11         /* compare j_byte with half_m_byte */
    jge     j_done

    /* u_byte = k_byte + j_byte */
    leaq    (%r8, %r11), %rax
    /* v_byte = u_byte + half_m_byte */
    leaq    (%rax, %r9), %rdx

    /* Load u, v, twiddle factor */
    vmovupd (%r13, %rax), %xmm4   /* u */
    vmovupd (%r13, %rdx), %xmm0   /* v */
    vmovupd (%r12, %r14), %xmm1   /* twiddle */

    /* Complex multiply: t = v * twiddle
     * v = (vr, vi) in xmm0, w = (wr, wi) in xmm1
     * Result t = (vr*wr - vi*wi, vr*wi + vi*wr) in xmm0
     */
    vmovapd %xmm0, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm2      /* swap v: xmm2 = (vi, vr) */
    vmulpd  %xmm0, %xmm1, %xmm0          /* xmm0 = (vr*wr, vi*wi) */
    vmulpd  %xmm2, %xmm1, %xmm2          /* xmm2 = (vi*wr, vr*wi) */

    /* xmm3 = swap(xmm0) = (vi*wi, vr*wr) */
    vmovapd %xmm0, %xmm3
    vshufpd $1, %xmm3, %xmm3, %xmm3
    vsubpd  %xmm3, %xmm0, %xmm0          /* xmm0 = (vr*wr - vi*wi, vi*wi - vr*wr) -> real in low */

    /* xmm3 = swap(xmm2) = (vr*wi, vi*wr) */
    vmovapd %xmm2, %xmm3
    vshufpd $1, %xmm3, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2          /* xmm2 = (vi*wr+vr*wi, vr*wi+vi*wr) -> imag in low */

    vunpcklpd %xmm0, %xmm2, %xmm0        /* xmm0 = [real, imag] = t */

    /* Butterfly: u +/- t */
    vaddpd  %xmm0, %xmm4, %xmm5          /* u + t */
    vsubpd  %xmm0, %xmm4, %xmm4          /* u - t */

    /* Store results */
    vmovupd %xmm5, (%r13, %rax)          /* y[u_idx] = u + t */
    vmovupd %xmm4, (%r13, %rdx)          /* y[v_idx] = u - t */

    /* Next j */
    addq    $16, %r11                    /* j_byte += 16 */
    addq    %r10, %r14                   /* tw_byte += wlen_byte */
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
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
