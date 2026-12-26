/* FFT implementation for x86-64 using AVX2.
 * Computes the DFT of n complex numbers (n power of 2) without normalization.
 * Uses iterative Cooley-Tukey with bit-reversal permutation and vectorized butterflies.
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

    /* Arguments: rdi=n, rsi=tw, rdx=x, rcx=y */
    movq    %rdi, %rbx          /* n */
    movq    %rsi, %r12          /* twiddle factors */
    movq    %rdx, %r14          /* input x */
    movq    %rcx, %r13          /* output y */

    /* Compute log2(n) */
    bsrq    %rbx, %rbp          /* %rbp = log2(n) */

    /* ------------------------------------------------------------
     * Bit-reversal permutation: copy x to y in bit-reversed order.
     * ------------------------------------------------------------ */
    xorq    %r15, %r15          /* i = 0 */
.copy_loop:
    movq    %r15, %r8           /* copy i to r8 for bit-reversal */
    xorq    %r9, %r9            /* rev = 0 */
    movq    %rbp, %r10          /* counter = log2n */
    testq   %r10, %r10
    jz      .rev_done
.rev_loop:
    shlq    $1, %r9
    andq    $1, %r8
    orq     %r8, %r9
    shrq    $1, %r8
    decq    %r10
    jnz     .rev_loop
.rev_done:
    /* Load complex number i from x */
    movq    %r15, %rax
    salq    $4, %rax            /* byte offset = 16*i */
    vmovupd (%r14,%rax), %xmm0
    /* Store to bit-reversed position in y */
    movq    %r9, %rax
    salq    $4, %rax            /* byte offset = 16*rev */
    vmovupd %xmm0, (%r13,%rax)
    incq    %r15
    cmpq    %rbx, %r15
    jl      .copy_loop

    /* ------------------------------------------------------------
     * Length-2 butterflies (scalar)
     * ------------------------------------------------------------ */
    movq    %rbx, %rax
    shrq    $1, %rax            /* step = n/2 (not used for twiddle index) */
    vmovupd (%r12), %xmm6       /* tw[0] */
    xorq    %r11, %r11          /* i = 0 */
.len2_loop:
    /* u = y[2*i], v = y[2*i+2] */
    movq    %r11, %rax
    salq    $4, %rax
    vmovupd (%r13,%rax), %xmm0          /* u */
    vmovupd 16(%r13,%rax), %xmm1        /* v */

    /* Complex multiply: v *= tw0 (result in xmm7) */
    vmovapd %xmm1, %xmm7
    vshufpd $1, %xmm7, %xmm7, %xmm8     /* xmm8 = swap(v) */
    vmulpd  %xmm6, %xmm8, %xmm8
    vmulpd  %xmm6, %xmm7, %xmm7
    vshufpd $1, %xmm7, %xmm7, %xmm9
    vsubpd  %xmm9, %xmm7, %xmm9
    vshufpd $1, %xmm8, %xmm8, %xmm8
    vaddpd  %xmm8, %xmm8, %xmm8
    vblendpd $2, %xmm8, %xmm9, %xmm7    /* xmm7 = v*tw0 */

    /* Butterfly: u +/- v*tw0 */
    vmovapd %xmm0, %xmm8
    vaddpd  %xmm7, %xmm0, %xmm0         /* u + v*tw0 */
    vsubpd  %xmm7, %xmm8, %xmm8         /* u - v*tw0 */

    /* Store results */
    vmovupd %xmm0, (%r13,%rax)
    vmovupd %xmm8, 16(%r13,%rax)

    addq    $2, %r11
    cmpq    %rbx, %r11
    jl      .len2_loop

    /* ------------------------------------------------------------
     * Main loop for lengths 4, 8, ..., n (vectorized, 2 complex per iteration)
     * ------------------------------------------------------------ */
    movq    $4, %r8               /* len = 4 */
.main_len_loop:
    movq    %r8, %r9
    shrq    $1, %r9               /* half = len/2 */

    /* step = n / len */
    movq    %rbx, %rax
    xorq    %rdx, %rdx
    divq    %r8
    movq    %rax, %r10            /* step */

    /* Precompute 16*step for twiddle offset increments */
    movq    %r10, %r14
    salq    $4, %r14              /* r14 = 16*step */

    /* Loop over i (start of each sub-FFT) */
    xorq    %r11, %r11            /* i = 0 */
.main_i_loop:
    /* Base pointers for u and v */
    movq    %r11, %rax
    salq    $4, %rax
    addq    %r13, %rax
    movq    %rax, %rsi            /* u_ptr = y + 16*i */

    leaq    (%r11,%r9), %rax
    salq    $4, %rax
    addq    %r13, %rax
    movq    %rax, %rdi            /* v_ptr = y + 16*(i+half) */

    xorq    %rax, %rax            /* tw0_offset = 0 */
    xorq    %r15, %r15            /* j = 0 */

.main_j_loop:
    /* Load two complex numbers (4 doubles) from u and v */
    vmovupd (%rsi), %ymm0         /* u0, u1 */
    vmovupd (%rdi), %ymm1         /* v0, v1 */

    /* Load twiddle factors tw0 and tw1 (each 2 doubles) */
    vmovupd (%r12,%rax), %xmm4    /* tw0 */
    leaq    (%r12,%rax), %rdx
    vmovupd (%rdx,%r14), %xmm5    /* tw1 = tw0 + 16*step */

    /* Extract high halves (u1, v1) */
    vextractf128 $1, %ymm0, %xmm2 /* u1 */
    vextractf128 $1, %ymm1, %xmm3 /* v1 */
    /* Now: xmm0=u0, xmm1=v0, xmm2=u1, xmm3=v1, xmm4=tw0, xmm5=tw1 */

    /* ---- Complex multiply v0 * tw0 -> xmm6 ---- */
    vmovapd %xmm1, %xmm6
    vshufpd $1, %xmm6, %xmm6, %xmm8
    vmulpd  %xmm4, %xmm8, %xmm8
    vmulpd  %xmm4, %xmm6, %xmm6
    vshufpd $1, %xmm6, %xmm6, %xmm9
    vsubpd  %xmm9, %xmm6, %xmm9
    vshufpd $1, %xmm8, %xmm8, %xmm8
    vaddpd  %xmm8, %xmm8, %xmm8
    vblendpd $2, %xmm8, %xmm9, %xmm6   /* xmm6 = v0*tw0 */

    /* ---- Complex multiply v1 * tw1 -> xmm7 ---- */
    vmovapd %xmm3, %xmm7
    vshufpd $1, %xmm7, %xmm7, %xmm8
    vmulpd  %xmm5, %xmm8, %xmm8
    vmulpd  %xmm5, %xmm7, %xmm7
    vshufpd $1, %xmm7, %xmm7, %xmm9
    vsubpd  %xmm9, %xmm7, %xmm9
    vshufpd $1, %xmm8, %xmm8, %xmm8
    vaddpd  %xmm8, %xmm8, %xmm8
    vblendpd $2, %xmm8, %xmm9, %xmm7   /* xmm7 = v1*tw1 */

    /* ---- Butterfly ---- */
    /* u0 +/- v0*tw0 */
    vmovapd %xmm0, %xmm8
    vaddpd  %xmm6, %xmm0, %xmm0        /* u0 + v0*tw0 */
    vsubpd  %xmm6, %xmm8, %xmm8        /* u0 - v0*tw0 */

    /* u1 +/- v1*tw1 */
    vmovapd %xmm2, %xmm9
    vaddpd  %xmm7, %xmm2, %xmm2        /* u1 + v1*tw1 */
    vsubpd  %xmm7, %xmm9, %xmm9        /* u1 - v1*tw1 */

    /* Combine low halves (xmm0, xmm2) into ymm2 for store */
    vmovapd %xmm0, %ymm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    /* Combine high halves (xmm8, xmm9) into ymm3 for store */
    vmovapd %xmm8, %ymm3
    vinsertf128 $1, %xmm9, %ymm3, %ymm3

    /* Store results */
    vmovupd %ymm2, (%rsi)
    vmovupd %ymm3, (%rdi)

    /* Advance pointers and offsets */
    addq    $32, %rsi
    addq    $32, %rdi
    addq    %r14, %rax
    addq    %r14, %rax               /* tw0_offset += 2*16*step = 32*step */
    addq    $2, %r15
    cmpq    %r9, %r15
    jl      .main_j_loop

    /* Next i */
    addq    %r8, %r11
    cmpq    %rbx, %r11
    jl      .main_i_loop

    /* Next length */
    salq    $1, %r8
    cmpq    %rbx, %r8
    jle     .main_len_loop

    /* ------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
