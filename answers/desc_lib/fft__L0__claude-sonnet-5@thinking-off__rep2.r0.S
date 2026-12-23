/* fft.S - x86-64 AT&T syntax implementation of fft()
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * SysV AMD64 calling convention:
 *   rdi = n
 *   rsi = tw
 *   rdx = x
 *   rcx = y
 */

    .text
    .globl fft
    .type fft, @function

fft:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Keep args in stable registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* tw */
    movq    %rdx, %r14        /* x */
    movq    %rcx, %r15        /* y */

    /* ---- compute bits: smallest bits with (1<<bits) >= n ---- */
    xorq    %rax, %rax        /* bits = 0 */
    movq    $1, %rbx          /* 1L << bits */
cbits_loop:
    cmpq    %r12, %rbx
    jge     cbits_done
    addq    %rbx, %rbx
    incq    %rax
    jmp     cbits_loop
cbits_done:
    movq    %rax, %rbp        /* bits stored in rbp */

    /* ---- bit-reversal permutation ----
     * for i in [0, n):
     *   r = reverse_bits(i, bits)
     *   y[2r] = x[2i]; y[2r+1] = x[2i+1]
     */
    xorq    %r8, %r8          /* i = 0 */
perm_loop:
    cmpq    %r12, %r8
    jge     perm_done

    xorq    %r9, %r9          /* r = 0 */
    xorq    %r10, %r10        /* b = 0 */
    movq    %r8, %r11         /* temp copy of i for shifting */
perm_bit_loop:
    cmpq    %rbp, %r10
    jge     perm_bit_done
    movq    %r11, %rax
    andq    $1, %rax          /* bit = (i >> b) & 1, using shifting i progressively */
    /* shift target position = bits - 1 - b */
    movq    %rbp, %rcx
    subq    %r10, %rcx
    decq    %rcx              /* rcx = bits - 1 - b */
    movq    %rax, %rdx
    shlq    %cl, %rdx
    orq     %rdx, %r9
    shrq    $1, %r11          /* i >>= 1 for next bit */
    incq    %r10
    jmp     perm_bit_loop
perm_bit_done:

    /* y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1] */
    movq    %r9, %rax
    shlq    $4, %rax          /* r*16 bytes = offset for 2 doubles */
    movq    %r8, %rdx
    shlq    $4, %rdx          /* i*16 */
    movsd   (%r14, %rdx), %xmm0
    movsd   8(%r14, %rdx), %xmm1
    movsd   %xmm0, (%r15, %rax)
    movsd   %xmm1, 8(%r15, %rax)

    incq    %r8
    jmp     perm_loop
perm_done:

    /* ---- iterative FFT stages ----
     * for (len = 2; len <= n; len *= 2) {
     *   half = len/2; step = n/len;
     *   for (s = 0; s < n; s += len)
     *     for (j = 0; j < half; j++) { ... }
     * }
     */
    cmpq    $1, %r12
    jle     fft_end           /* n == 1: nothing to do after permutation */

    movq    $2, %rbx          /* len = 2 */
stage_loop:
    cmpq    %r12, %rbx
    jg      fft_end

    movq    %rbx, %r8
    shrq    $1, %r8           /* half = len/2 */
    movq    %r12, %r9
    xorq    %rdx, %rdx
    divq_step_placeholder:
    /* step = n/len  -> use div */
    movq    %r12, %rax
    xorq    %rdx, %rdx
    divq    %rbx              /* rax = n/len (len fits, no overflow since len<=n) */
    movq    %rax, %r9         /* step */

    xorq    %r10, %r10        /* s = 0 */
s_loop:
    cmpq    %r12, %r10
    jge     s_done

    xorq    %r11, %r11        /* j = 0 */
j_loop:
    cmpq    %r8, %r11
    jge     j_done

    /* wr = tw[2*j*step], wi = tw[2*j*step+1] */
    movq    %r11, %rax
    imulq   %r9, %rax         /* j*step */
    shlq    $4, %rax          /* *16 bytes (2 doubles) */
    movsd   (%r13, %rax), %xmm0   /* wr */
    movsd   8(%r13, %rax), %xmm1  /* wi */

    /* a = y + 2*(s+j); b = y + 2*(s+j+half) */
    movq    %r10, %rcx
    addq    %r11, %rcx        /* s+j */
    movq    %rcx, %rdx
    addq    %r8, %rdx         /* s+j+half */
    shlq    $4, %rcx          /* offset for a, bytes */
    shlq    $4, %rdx          /* offset for b, bytes */

    leaq    (%r15, %rcx), %rsi  /* a pointer */
    leaq    (%r15, %rdx), %rdi  /* b pointer */

    movsd   (%rdi), %xmm2     /* b0 */
    movsd   8(%rdi), %xmm3    /* b1 */

    /* tr = wr*b0 - wi*b1 */
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4      /* wr*b0 */
    movsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5      /* wi*b1 */
    subsd   %xmm5, %xmm4      /* tr */

    /* ti = wr*b1 + wi*b0 */
    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6      /* wr*b1 */
    movsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7      /* wi*b0 */
    addsd   %xmm7, %xmm6      /* ti */

    movsd   (%rsi), %xmm8     /* a0 */
    movsd   8(%rsi), %xmm9    /* a1 */

    /* b0_new = a0 - tr ; b1_new = a1 - ti */
    movsd   %xmm8, %xmm10
    subsd   %xmm4, %xmm10
    movsd   %xmm10, (%rdi)

    movsd   %xmm9, %xmm11
    subsd   %xmm6, %xmm11
    movsd   %xmm11, 8(%rdi)

    /* a0_new = a0 + tr ; a1_new = a1 + ti */
    addsd   %xmm4, %xmm8
    movsd   %xmm8, (%rsi)

    addsd   %xmm6, %xmm9
    movsd   %xmm9, 8(%rsi)

    incq    %r11
    jmp     j_loop
j_done:

    addq    %rbx, %r10        /* s += len */
    jmp     s_loop
s_done:

    addq    %rbx, %rbx        /* len *= 2 */
    jmp     stage_loop

fft_end:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size fft, .-fft
