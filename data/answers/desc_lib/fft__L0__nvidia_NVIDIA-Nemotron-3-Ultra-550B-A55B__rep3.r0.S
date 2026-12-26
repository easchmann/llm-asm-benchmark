/* fft.S - x86-64 implementation of iterative FFT with bit-reversal */
/* Uses AVX (VEX-encoded 128-bit) for the butterfly computation. */

.text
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

    /* Arguments: rdi=n, rsi=tw, rdx=x, rcx=y */
    movq    %rdi, %r15        /* n */
    movq    %rsi, %r14        /* tw */
    movq    %rdx, %r13        /* x */
    movq    %rcx, %r12        /* y */

    /* ------------------------------------------------------------
     * Bit-reversal permutation: copy x -> y in bit-reversed order
     * ------------------------------------------------------------ */
    /* Compute bits = log2(n) */
    movq    %r15, %rax
    bsrq    %rax, %rax        /* rax = bits (n is power of 2) */
    movq    %rax, %rbx        /* rbx = bits */

    xorq    %r8, %r8          /* i = 0 */
.bitrev_loop:
    cmpq    %r8, %r15
    jge     .bitrev_done

    /* Compute r = bit_reverse(i, bits) */
    movq    %r8, %r9          /* r9 = i */
    xorq    %r10, %r10        /* r10 = r = 0 */
    movq    %rbx, %rcx        /* rcx = bits counter */
.bitrev_inner:
    testq   %rcx, %rcx
    jz      .bitrev_inner_done
    shlq    $1, %r10          /* r <<= 1 */
    movq    %r9, %r11
    andq    $1, %r11          /* r11 = i & 1 */
    orq     %r11, %r10        /* r |= (i & 1) */
    shrq    $1, %r9           /* i >>= 1 */
    decq    %rcx
    jmp     .bitrev_inner
.bitrev_inner_done:

    /* Load x[2*i] and x[2*i+1] (16 bytes) */
    movq    %r8, %rax
    shlq    $4, %rax          /* byte offset = 16*i */
    vmovupd (%r13,%rax), %xmm0

    /* Store to y[2*r] and y[2*r+1] */
    movq    %r10, %rax
    shlq    $4, %rax          /* byte offset = 16*r */
    vmovupd %xmm0, (%r12,%rax)

    incq    %r8
    jmp     .bitrev_loop
.bitrev_done:

    /* ------------------------------------------------------------
     * Iterative FFT loops
     * ------------------------------------------------------------ */
    movq    $2, %r8           /* len = 2 */
.outer_loop:
    cmpq    %r8, %r15
    jg      .outer_done

    movq    %r8, %r9
    shrq    $1, %r9           /* half = len/2 */

    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %r8               /* rax = step = n/len */
    movq    %rax, %r10        /* r10 = step */

    xorq    %r11, %r11        /* s = 0 */
.s_loop:
    cmpq    %r11, %r15
    jge     .s_done

    xorq    %rdx, %rdx        /* j = 0 */
.j_loop:
    cmpq    %rdx, %r9
    jge     .j_done

    /* Twiddle factor offset = 16 * j * step */
    movq    %rdx, %rax
    imulq   %r10, %rax        /* j * step */
    shlq    $4, %rax          /* *16 */

    /* Load wr, wi */
    vmovupd (%r14,%rax), %xmm0        /* xmm0 = (wr, wi) */

    /* a offset = 16*(s+j) */
    movq    %r11, %rax
    addq    %rdx, %rax
    shlq    $4, %rax

    /* b offset = 16*(s+j+half) */
    movq    %r11, %rbx
    addq    %rdx, %rbx
    addq    %r9, %rbx
    shlq    $4, %rbx

    /* Load b = (br, bi) and a = (ar, ai) */
    vmovupd (%r12,%rbx), %xmm1        /* xmm1 = (br, bi) */
    vmovupd (%r12,%rax), %xmm2        /* xmm2 = (ar, ai) */

    /* --------------------------------------------------------
     * Complex multiply: (wr + i*wi) * (br + i*bi)
     * tr = wr*br - wi*bi
     * ti = wr*bi + wi*br
     * -------------------------------------------------------- */
    /* xmm3 = (wr*br, wi*bi) */
    vmulpd  %xmm1, %xmm0, %xmm3

    /* xmm4 = (wi, wr)  -- swap wr,wi */
    vpermilpd $0b10, %xmm0, %xmm4

    /* xmm5 = (bi, br)  -- swap br,bi */
    vpermilpd $0b10, %xmm1, %xmm5

    /* xmm4 = (wi*bi, wr*br) */
    vmulpd  %xmm5, %xmm4, %xmm4

    /* xmm5 = (wr*bi, wi*br) */
    vmulpd  %xmm5, %xmm0, %xmm5

    /* xmm6 = (wr*br - wi*bi, wi*bi - wr*br) = (tr, -tr) */
    vsubpd  %xmm4, %xmm3, %xmm6

    /* Horizontal add of xmm5 to get ti */
    vpermilpd $0b10, %xmm5, %xmm7     /* xmm7 = (wi*br, wr*bi) */
    vaddpd  %xmm7, %xmm5, %xmm5       /* xmm5 = (ti, ti) */

    /* Broadcast tr to both slots: xmm8 = (tr, tr) */
    vpermilpd $0b00, %xmm6, %xmm8

    /* Combine tr and ti: xmm8 = (tr, ti) */
    vunpcklpd %xmm5, %xmm8, %xmm8

    /* new_b = a - (tr, ti) */
    vsubpd  %xmm8, %xmm2, %xmm9

    /* new_a = a + (tr, ti) */
    vaddpd  %xmm8, %xmm2, %xmm10

    /* Store results */
    vmovupd %xmm9, (%r12,%rbx)        /* store to b */
    vmovupd %xmm10, (%r12,%rax)       /* store to a */

    incq    %rdx
    jmp     .j_loop
.j_done:

    addq    %r8, %r11
    jmp     .s_loop
.s_done:

    shlq    $1, %r8           /* len *= 2 */
    jmp     .outer_loop
.outer_done:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
