/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
 * Uses SSE2 + AVX (128-bit VEX) instructions only.
 *
 * Register usage:
 *   rdi = n, rsi = tw, rdx = x, rcx = y  (as passed in)
 *   r8..r15, rax, rbx, rbp : temporaries (callee-saved ones preserved)
 */

        .text
        .globl  fft
        .type   fft, @function

fft:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

/* ---------------- bits = log2(n) ---------------- */
        xor     %r8d, %r8d              /* r8 = bits */
        mov     $1, %rax
.Lbits:
        cmp     %rdi, %rax              /* while (1 << bits) < n */
        jae     .Lbits_done
        add     %rax, %rax
        inc     %r8
        jmp     .Lbits
.Lbits_done:

/* ---------------- bit-reversal permutation: element r of y = element i of x ----
 * y[2*r] and y[2*r+1] are the two doubles of complex element r (byte offset 16*r),
 * and x[2*i], x[2*i+1] are complex element i (byte offset 16*i), so each transfer
 * is a single 16-byte move.
 */
        xor     %r10d, %r10d            /* r10 = i */
.Lrev_outer:
        xor     %eax, %eax              /* rax = r */
        mov     %r10, %r11              /* r11 = t = i */
        mov     %r8, %r9                /* r9 = bits */
        test    %r9, %r9
        jz      .Lcopy
.Lrev_inner:
        shr     $1, %r11                /* CF = next low bit of i */
        adc     %rax, %rax              /* r = r*2 + bit */
        dec     %r9
        jnz     .Lrev_inner
.Lcopy:
        mov     %r10, %r12
        shl     $4, %r12                /* r12 = byte offset of x[i] (16*i) */
        mov     %rax, %r13
        shl     $4, %r13                /* r13 = byte offset of y[r] (16*r) */
        vmovups (%rdx,%r12), %xmm0
        vmovups %xmm0, (%rcx,%r13)
        inc     %r10
        cmp     %rdi, %r10
        jb      .Lrev_outer

/* ---------------- Cooley-Tukey stages ---------------- */
/* Loops reordered within each stage (pairs are disjoint per stage):
 *   for len = 2..n: for j = 0..half-1: for s = 0..n/len-1: butterfly
 */
        mov     $2, %r12                /* r12 = len */
.Lstage:
        cmp     %rdi, %r12
        jg      .Ldone

        mov     %r12, %r13
        shr     $1, %r13                /* r13 = half = len/2 */

        mov     %r13, %r9
        shl     $4, %r9                 /* r9 = half*16 (byte offset a->b) */

        mov     %r12, %r10
        shl     $4, %r10                /* r10 = len*16 (block step in bytes) */

        mov     %rdi, %rax
        xor     %edx, %edx
        div     %r12                    /* rax = step = n/len */
        mov     %rax, %r11              /* r11 = step */
        mov     %r11, %r14
        shl     $4, %r14                /* r14 = twiddle byte stride = step*16 */

        xor     %r15d, %r15d            /* r15 = j*16 */
        xor     %r8d, %r8d              /* r8 = j */
.Ljloop:
        mov     %r15, %rax
        imul    %r11, %rax              /* 16 * (j * step) : twiddle byte offset */
        vmovsd  (%rsi,%rax), %xmm0
        vmovsd  8(%rsi,%rax), %xmm1
        vunpcklpd %xmm1, %xmm0, %xmm0    /* xmm0 = [wr, wi] */

        lea     (%rcx,%r15), %rbp       /* rbp = &y[2*(s+j)] walking blocks */
        mov     %r11, %rbx              /* rbx = number of s blocks = step */
.Lsloop:
        vmovups (%rbp), %xmm2           /* xmm2 = a = [ar, ai] */
        vmovups (%rbp,%r9), %xmm3       /* xmm3 = b = [br, bi] */
        vpermilpd $1, %xmm3, %xmm4      /* xmm4 = [bi, br] */
        vpermilpd $0, %xmm0, %xmm5      /* xmm5 = [wr, wr] */
        vpermilpd $3, %xmm0, %xmm6      /* xmm6 = [wi, wi] */
        vmulpd   %xmm3, %xmm5, %xmm5    /* xmm5 = [wr*br, wr*bi] */
        vmulpd   %xmm4, %xmm6, %xmm6    /* xmm6 = [wi*bi, wi*br] */
        vaddsubpd %xmm6, %xmm5, %xmm7   /* xmm7 = [wr*br - wi*bi, wr*bi + wi*br] = [tr, ti] */
        vaddpd   %xmm7, %xmm2, %xmm1    /* a + t */
        vsubpd   %xmm7, %xmm2, %xmm8    /* a - t */
        vmovups  %xmm1, (%rbp)          /* y[s+j]   = a + t */
        vmovups  %xmm8, (%rbp,%r9)      /* y[s+j+half] = a - t */
        add      %r10, %rbp
        dec      %rbx
        jnz      .Lsloop

        add      $16, %r15
        inc      %r8
        cmp      %r13, %r8
        jb       .Ljloop

        add      %r12, %r12             /* len *= 2 */
        jmp      .Lstage

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   fft, . - fft
