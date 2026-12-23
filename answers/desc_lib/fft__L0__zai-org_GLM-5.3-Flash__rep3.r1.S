/* fft.S - bit-reversal DIT FFT with precomputed twiddle table.
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * System V AMD64: rdi = n, rsi = tw, rdx = x, rcx = y.
 * Uses SSE2 only (movupd, unpck, pshufd, mulpd, addpd, subpd).
 *
 * Butterfly convention (must match reference):
 *   t = w * b;  a_new = a + t;  b_new = a - t;
 * where a = y[s+j], b = y[s+j+half], w = tw[j*step].
 */
    .text
    .globl fft
    .type fft, @function

fft:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* xmm7 = (0.0, -0.0): xor lane0 keeps wi, flips sign of lane1 */
    movapd .Lsignmask(%rip), %xmm7

    /* ---- bits = smallest count with (1 << bits) >= n ---- */
    xor %r8, %r8                    /* bits = 0 */
    mov $1, %r9
.Lbits_loop:
    cmp %rdi, %r9
    jae .Lbits_done
    add %r9, %r9
    inc %r8
    jmp .Lbits_loop
.Lbits_done:

    /* ---- bit-reversal permutation: y[rev(i)] = x[i] ----
     * r = ((r << 1) | (i & 1)), i >>= 1, repeated `bits` times. */
    xor %r10, %r10                  /* i = 0 */
.Lcopy_loop:
    cmp %rdi, %r10
    jae .Lcopy_done
    mov %r10, %r11                  /* t = i */
    xor %r12, %r12                  /* r = 0 */
    mov %r8, %rbx                   /* loop counter = bits */
.Lrev_loop:
    test %rbx, %rbx
    je .Lrev_end
    shl $1, %r12
    mov %r11, %rax
    and $1, %rax
    or %rax, %r12
    shr $1, %r11
    dec %rbx
    jmp .Lrev_loop
.Lrev_end:
    mov %r10, %rax
    shl $4, %rax                    /* byte offset 16*i (2 doubles) */
    movupd (%rdx,%rax), %xmm0
    mov %r12, %rax
    shl $4, %rax                    /* byte offset 16*r */
    movupd %xmm0, (%rcx,%rax)
    inc %r10
    jmp .Lcopy_loop
.Lcopy_done:

    /* ---- butterfly stages: len = 2, 4, 8, ..., n ---- */
    mov $2, %r8                     /* len */
.Lstage_loop:
    cmp %rdi, %r8
    ja .Lfft_done
    mov %r8, %r12
    shr $1, %r12                    /* half = len/2 */
    mov %r12, %r13
    shl $4, %r13                    /* 16*half: byte distance a_ptr -> b_ptr */
    mov %rdi, %rax
    xor %rdx, %rdx                  /* clear ALL of rdx (div uses rdx:rax) */
    div %r8                         /* rax = step = n/len (x no longer needed) */
    shl $4, %rax
    mov %rax, %r9                   /* 16*step: twiddle advance per j */
    xor %r14, %r14                  /* s = 0 */
.Lblock_loop:
    mov %r14, %rbp
    shl $4, %rbp
    add %rcx, %rbp                  /* rbp = y + 16*s  (pointer to a) */
    xor %eax, %eax                  /* twiddle byte offset = 16*j*step: reset for every block */
    xor %r15, %r15                  /* j = 0 */
.Lj_loop:
    movsd (%rsi,%rax), %xmm1        /* wr */
    movsd 8(%rsi,%rax), %xmm2       /* wi */
    unpcklpd %xmm2, %xmm1           /* xmm1 = (wr, wi) */
    movupd (%rbp), %xmm4            /* xmm4 = (a0, a1) */
    movupd (%rbp,%r13), %xmm0       /* xmm0 = (b0, b1) */
    movapd %xmm1, %xmm3
    unpcklpd %xmm3, %xmm3           /* xmm3 = (wr, wr) */
    unpckhpd %xmm1, %xmm1           /* xmm1 = (wi, wi) */
    xorpd %xmm7, %xmm1              /* xmm1 = (wi, -wi) */
    mulpd %xmm0, %xmm3              /* xmm3 = (wr*b0, wr*b1) */
    pshufd $0x4E, %xmm0, %xmm0      /* xmm0 = (b1, b0) */
    mulpd %xmm0, %xmm1              /* xmm1 = (wi*b1, -wi*b0) */
    subpd %xmm1, %xmm3              /* xmm3 = t = (wr*b0 - wi*b1, wr*b1 + wi*b0) */
    movapd %xmm4, %xmm5
    addpd %xmm3, %xmm4              /* a + t */
    subpd %xmm3, %xmm5              /* a - t */
    movupd %xmm4, (%rbp)            /* a = a + t */
    movupd %xmm5, (%rbp,%r13)       /* b = a - t */
    add $16, %rbp                   /* next a (s + j + 1) */
    add %r9, %rax                   /* next twiddle: +16*step bytes */
    inc %r15
    cmp %r12, %r15
    jb .Lj_loop                     /* while j < half */
    add %r8, %r14                   /* s += len */
    cmp %rdi, %r14
    jb .Lblock_loop                 /* while s < n */
    add %r8, %r8                    /* len *= 2 */
    jmp .Lstage_loop
.Lfft_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size fft, .-fft

    .section .rodata
    .align 16
.Lsignmask:
    .quad 0x0000000000000000        /*  0.0 */
    .quad 0x8000000000000000        /* -0.0 (sign bit) */
