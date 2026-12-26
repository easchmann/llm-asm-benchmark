/* fft.S - x86-64 AT&T syntax, SysV ABI
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * rdi = n, rsi = tw, rdx = x, rcx = y
 */
    .text
    .globl fft
    .type fft,@function

fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r15          /* r15 = n */
    movq    %rsi, %r14          /* r14 = tw */
    movq    %rdx, %r13          /* r13 = x */
    movq    %rcx, %r12          /* r12 = y */

    /* ---- compute bits: smallest b with (1<<b) >= n ---- */
    xorq    %rbx, %rbx          /* rbx = bits */
    movq    $1, %rax
.bits_loop:
    cmpq    %r15, %rax
    jge     .bits_done
    addq    $1, %rbx
    shlq    $1, %rax
    jmp     .bits_loop
.bits_done:
    /* rbx = bits */

    /* ---- bit-reversal permutation copy from x to y ---- */
    xorq    %r8, %r8            /* r8 = i */
.perm_loop:
    cmpq    %r15, %r8
    jge     .perm_done

    xorq    %r9, %r9            /* r9 = r (result) */
    xorq    %r10, %r10          /* r10 = b */
    movq    %r8, %r11           /* r11 = i (copy to shift) */
.perm_bit_loop:
    cmpq    %rbx, %r10
    jge     .perm_bit_done
    movq    %r11, %rax
    andq    $1, %rax            /* bit = (i >> b) & 1, using shifting i itself */
    movq    %rbx, %rcx
    subq    %r10, %rcx
    decq    %rcx                /* shift amount = bits-1-b */
    shlq    %cl, %rax
    orq     %rax, %r9
    shrq    $1, %r11
    incq    %r10
    jmp     .perm_bit_loop
.perm_bit_done:
    /* r9 = r */

    /* y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]; */
    leaq    (%r8,%r8), %rax     /* 2*i */
    leaq    (%r13,%rax,8), %rcx /* &x[2*i] */
    movsd   (%rcx), %xmm0
    movsd   8(%rcx), %xmm1

    leaq    (%r9,%r9), %rax     /* 2*r */
    leaq    (%r12,%rax,8), %rcx /* &y[2*r] */
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)

    incq    %r8
    jmp     .perm_loop
.perm_done:

    /* ---- iterative FFT butterflies ---- */
    cmpq    $1, %r15
    jle     .fft_end

    movq    $2, %rbp            /* rbp = len */
.len_loop:
    cmpq    %r15, %rbp
    jg      .fft_end

    movq    %rbp, %r8
    sarq    $1, %r8             /* r8 = half */

    movq    %r15, %r9
    xorq    %rdx, %rdx
    movq    %r9, %rax
    movq    %rbp, %rcx
    /* step = n / len */
    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %rbp                /* rax = n/len, using unsigned div (n,len positive) */
    movq    %rax, %r9           /* r9 = step */

    xorq    %r10, %r10          /* r10 = s */
.s_loop:
    cmpq    %r15, %r10
    jge     .s_done

    xorq    %r11, %r11          /* r11 = j */
.j_loop:
    cmpq    %r8, %r11
    jge     .j_done

    /* wr = tw[2*j*step], wi = tw[2*j*step+1] */
    movq    %r11, %rax
    imulq   %r9, %rax           /* j*step */
    leaq    (%rax,%rax), %rax   /* 2*j*step */
    leaq    (%r14,%rax,8), %rcx /* &tw[2*j*step] */
    movsd   (%rcx), %xmm0       /* wr */
    movsd   8(%rcx), %xmm1      /* wi */

    /* a = y + 2*(s+j) */
    movq    %r10, %rax
    addq    %r11, %rax          /* s+j */
    leaq    (%rax,%rax), %rax   /* 2*(s+j) */
    leaq    (%r12,%rax,8), %rsi /* a pointer */

    /* b = y + 2*(s+j+half) */
    movq    %r10, %rax
    addq    %r11, %rax
    addq    %r8, %rax           /* s+j+half */
    leaq    (%rax,%rax), %rax
    leaq    (%r12,%rax,8), %rdi /* b pointer */

    movsd   (%rdi), %xmm2       /* b0 */
    movsd   8(%rdi), %xmm3      /* b1 */

    /* tr = wr*b0 - wi*b1 */
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4        /* wr*b0 */
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5        /* wi*b1 */
    subsd   %xmm5, %xmm4        /* tr */

    /* ti = wr*b1 + wi*b0 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6        /* wr*b1 */
    movapd  %xmm1, %xmm7
    mulsd   %xmm2, %xmm7        /* wi*b0 */
    addsd   %xmm7, %xmm6        /* ti */

    movsd   (%rsi), %xmm8       /* a0 */
    movsd   8(%rsi), %xmm9      /* a1 */

    /* b0 = a0 - tr ; b1 = a1 - ti */
    movapd  %xmm8, %xmm10
    subsd   %xmm4, %xmm10
    movapd  %xmm9, %xmm11
    subsd   %xmm6, %xmm11

    movsd   %xmm10, (%rdi)
    movsd   %xmm11, 8(%rdi)

    /* a0 = a0 + tr ; a1 = a1 + ti */
    addsd   %xmm4, %xmm8
    addsd   %xmm6, %xmm9
    movsd   %xmm8, (%rsi)
    movsd   %xmm9, 8(%rsi)

    incq    %r11
    jmp     .j_loop
.j_done:

    addq    %rbp, %r10
    jmp     .s_loop
.s_done:

    shlq    $1, %rbp
    jmp     .len_loop

.fft_end:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size fft, .-fft
