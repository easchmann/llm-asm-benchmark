# void fft(long n, const double *tw, const double *x, double *y)
#
# System V AMD64: rdi = n, rsi = tw, rdx = x, rcx = y
#
# Stage 1: compute bits = log2(n)
# Stage 2: bit-reversed copy of x into y
# Stage 3: iterative Cooley-Tukey butterflies
#
# Register usage (butterfly phase):
#   rdi = n, rsi = tw, rcx = y (persists)
#   r8  = len, r9 = half, r10 = twiddle advance in bytes (16*step)
#   r11 = s, rbx = ptr to a, r12 = ptr to b, r13 = ptr to twiddle,
#   r15 = butterfly counter within a segment

    .text
    .globl  fft
    .type   fft, @function
    .p2align 4
fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r15

    /* ---- bits = number of iterations such that (1 << bits) >= n ---- */
    xorl    %r8d, %r8d              /* bits = 0 */
    movl    $1, %eax                /* (1 << bits) */
.Lbits_loop:
    cmpq    %rdi, %rax
    jae     .Lbits_done
    incl    %r8d
    addq    %rax, %rax
    jmp     .Lbits_loop
.Lbits_done:

    /* ---- bit reversal permutation copy: x -> y ---- */
    xorl    %r9d, %r9d              /* i = 0 */
.Lrev_loop:
    movq    %r9, %rax               /* t = i */
    xorl    %r10d, %r10d            /* r = 0 */
    movq    %r8, %r11               /* loop over bits positions */
.Lrev_bits:
    testq   %r11, %r11
    jz      .Lrev_copy
    shlq    $1, %r10                /* r <<= 1 */
    shrq    $1, %rax                /* CF = lowest bit of i */
    adcq    $0, %r10                /* r |= bit */
    decq    %r11
    jmp     .Lrev_bits
.Lrev_copy:
    leaq    (%r9,%r9,1), %r15       /* 2*i */
    leaq    (%r10,%r10,1), %rax     /* 2*r */
    movupd  (%rdx,%r15,8), %xmm0    /* x[2i], x[2i+1] */
    movupd  %xmm0, (%rcx,%rax,8)    /* -> y[2r], y[2r+1] */
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrev_loop

    /* ---- butterfly stages ---- */
    movl    $2, %r8d                /* len = 2 */
    movl    $1, %r9d                /* half = 1 */
    movq    %rdi, %r10
    shlq    $3, %r10                /* twiddle advance = 16*step bytes; step = n/len,
                                       so 16*step starts at 8n and halves per stage */
.Lstage:
    cmpq    %rdi, %r8
    ja      .Ldone                  /* until len > n */
    xorl    %r11d, %r11d            /* s = 0 */
.Lsegment:
    /* pointers for this segment */
    movq    %r11, %rbx
    shlq    $4, %rbx
    addq    %rcx, %rbx              /* aptr = y + 16*s */
    movq    %rbx, %r12
    movq    %r9, %rax
    shlq    $4, %rax
    addq    %rax, %r12              /* bptr = aptr + 16*half */
    movq    %rsi, %r13              /* twiddle pointer = tw */
    movq    %r9, %r15               /* j runs over half butterflies */
.Lbutterfly:
    /* load twiddle [wr, wi] and form [wr,wr] / [wi,wi] */
    movupd  (%r13), %xmm0           /* xmm0 = [wr, wi] */
    movapd  %xmm0, %xmm4
    unpcklpd %xmm4, %xmm4           /* xmm4 = [wr, wr] */
    unpckhpd %xmm0, %xmm0           /* xmm0 = [wi, wi] */
    /* load b */
    movupd  (%r12), %xmm2           /* xmm2 = [b0, b1] */
    movapd  %xmm2, %xmm3
    shufps  $0x4e, %xmm3, %xmm3     /* xmm3 = [b1, b0] */
    /* p = [wr*b0, wr*b1], q = [wi*b1, wi*b0] */
    mulpd   %xmm2, %xmm4            /* xmm4 = p */
    mulpd   %xmm3, %xmm0            /* xmm0 = q */
    /* A = p + q : [wr*b0 + wi*b1, wr*b1 + wi*b0]
       B = p - q : [wr*b0 - wi*b1, wr*b1 - wi*b0]
       t = [tr, ti] = [B.re, A.im] */
    movapd  %xmm4, %xmm5
    addpd   %xmm0, %xmm5            /* xmm5 = A */
    subpd   %xmm0, %xmm4            /* xmm4 = B */
    shufpd  $0x02, %xmm5, %xmm4     /* xmm4 = t = [tr, ti] */
    /* a = a + t, b = a_old - t */
    movupd  (%rbx), %xmm6           /* xmm6 = [a0, a1] */
    movapd  %xmm6, %xmm1
    subpd   %xmm4, %xmm1            /* a - t */
    addpd   %xmm4, %xmm6            /* a + t */
    movupd  %xmm1, (%r12)           /* store new b */
    movupd  %xmm6, (%rbx)           /* store new a */
    /* advance pointers */
    addq    $16, %rbx
    addq    $16, %r12
    addq    %r10, %r13              /* next twiddle: tw + 16*j*step */
    decq    %r15
    jnz     .Lbutterfly
    addq    %r8, %r11               /* s += len */
    cmpq    %rdi, %r11
    jb      .Lsegment
    /* next stage: len *= 2, half *= 2, twiddle stride /= 2 */
    shlq    $1, %r8
    shlq    $1, %r9
    shrq    $1, %r10
    jmp     .Lstage
.Ldone:
    pop     %r15
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   fft, .-fft
