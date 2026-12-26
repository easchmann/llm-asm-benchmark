/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux SysV calling convention.
 *
 * Arguments:
 *   rdi = n
 *   rsi = tw
 *   rdx = x
 *   rcx = y
 */
    .text
    .globl fft
    .type fft, @function

fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r15        /* n */
    movq    %rsi, %r14        /* tw */
    movq    %rdx, %r13        /* x */
    movq    %rcx, %r12        /* y */

    /* ---- compute bits: smallest bits such that (1<<bits) >= n ---- */
    xorq    %rbx, %rbx        /* bits = 0 */
    movq    $1, %rax
cnt_loop:
    cmpq    %r15, %rax
    jge     cnt_done
    shlq    $1, %rax
    incq    %rbx
    jmp     cnt_loop
cnt_done:
    /* rbx = bits */

    /* ---- bit-reversal permutation copy x -> y ---- */
    xorq    %rdi, %rdi        /* i = 0 */
bitrev_loop:
    cmpq    %r15, %rdi
    jge     bitrev_done

    xorq    %rsi, %rsi        /* r = 0 */
    movq    %rdi, %rax        /* tmp = i */
    xorq    %rcx, %rcx        /* b = 0 */
bitrev_bitloop:
    cmpq    %rbx, %rcx
    jge     bitrev_bitdone
    movq    %rax, %rdx
    andq    $1, %rdx          /* bit = (tmp) & 1, since we shift tmp */
    movq    %rbx, %r8
    decq    %r8
    subq    %rcx, %r8         /* shift = bits-1-b */
    shlq    %r8b, %rdx
    orq     %rdx, %rsi
    shrq    $1, %rax
    incq    %rcx
    jmp     bitrev_bitloop
bitrev_bitdone:
    /* rsi = r */

    /* y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]; */
    leaq    (%rdi,%rdi), %rax      /* 2*i */
    movsd   (%r13,%rax,8), %xmm0
    movsd   8(%r13,%rax,8), %xmm1
    leaq    (%rsi,%rsi), %rax      /* 2*r */
    movsd   %xmm0, (%r12,%rax,8)
    movsd   %xmm1, 8(%r12,%rax,8)

    incq    %rdi
    jmp     bitrev_loop
bitrev_done:

    /* if n == 1, nothing more to do */
    cmpq    $1, %r15
    jle     fft_ret

    /* ---- main FFT loops ----
     * len from 2 to n (doubling)
     * half = len/2, step = n/len
     * for s = 0; s < n; s += len
     *   for j = 0; j < half; j++
     */
    movq    $2, %rbp          /* rbp = len */
len_loop:
    cmpq    %r15, %rbp
    jg      fft_ret

    movq    %rbp, %r8
    shrq    $1, %r8           /* r8 = half */
    movq    %r15, %r9
    xorq    %rdx, %rdx
    divq    %rbp              /* careful: divides rax:rdx by rbp -> need rax=n */
    /* NOTE: we need step = n/len; set up properly below instead */
    jmp     len_loop_fixed

len_loop_fixed:
    /* recompute step = n/len cleanly */
    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %rbp              /* rax = n/len = step, rdx = remainder (0) */
    movq    %rax, %r9         /* r9 = step */

    xorq    %r10, %r10        /* s = 0 */
s_loop:
    cmpq    %r15, %r10
    jge     s_loop_done

    xorq    %r11, %r11        /* j = 0 */
j_loop:
    cmpq    %r8, %r11
    jge     j_loop_done

    /* wr = tw[2*j*step], wi = tw[2*j*step+1] */
    movq    %r11, %rax
    imulq   %r9, %rax         /* j*step */
    leaq    (%rax,%rax), %rax /* 2*j*step */
    movsd   (%r14,%rax,8), %xmm0   /* wr */
    movsd   8(%r14,%rax,8), %xmm1  /* wi */

    /* a = y + 2*(s+j); b = y + 2*(s+j+half) */
    movq    %r10, %rcx
    addq    %r11, %rcx        /* s+j */
    leaq    (%rcx,%rcx), %rcx /* 2*(s+j) */
    leaq    (%r12,%rcx,8), %rsi    /* a pointer */

    movq    %r8, %rdx
    addq    %rcx, %rdx        /* 2*(s+j) + half ... wait need 2*(s+j+half) */
    /* fix: 2*(s+j+half) = 2*(s+j) + 2*half */
    leaq    (%r8,%r8), %rdx   /* 2*half */
    addq    %rcx, %rdx        /* 2*(s+j) + 2*half = 2*(s+j+half) */
    leaq    (%r12,%rdx,8), %rdi    /* b pointer */

    movsd   (%rdi), %xmm2     /* b0 */
    movsd   8(%rdi), %xmm3    /* b1 */

    /* tr = wr*b0 - wi*b1 */
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4      /* wr*b0 */
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5      /* wi*b1 */
    subsd   %xmm5, %xmm4      /* tr */

    /* ti = wr*b1 + wi*b0 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6      /* wr*b1 */
    movapd  %xmm1, %xmm7
    mulsd   %xmm2, %xmm7      /* wi*b0 */
    addsd   %xmm7, %xmm6      /* ti */

    movsd   (%rsi), %xmm8     /* a0 */
    movsd   8(%rsi), %xmm9    /* a1 */

    /* b0 = a0 - tr; b1 = a1 - ti */
    movapd  %xmm8, %xmm10
    subsd   %xmm4, %xmm10
    movsd   %xmm10, (%rdi)

    movapd  %xmm9, %xmm11
    subsd   %xmm6, %xmm11
    movsd   %xmm11, 8(%rdi)

    /* a0 = a0 + tr; a1 = a1 + ti */
    addsd   %xmm4, %xmm8
    movsd   %xmm8, (%rsi)

    addsd   %xmm6, %xmm9
    movsd   %xmm9, 8(%rsi)

    incq    %r11
    jmp     j_loop
j_loop_done:

    addq    %rbp, %r10        /* s += len */
    jmp     s_loop
s_loop_done:

    shlq    $1, %rbp           /* len *= 2 */
    jmp     len_loop

fft_ret:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size fft, .-fft
