/* fft.S - iterative radix-2 Cooley-Tukey FFT, x86-64 AT&T syntax */

        .text
        .globl  fft
        .type   fft, @function

/* void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 */
fft:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        cmpq    $1, %rdi
        jne     .Lbig

        /* n == 1: y[0] = x[0], y[1] = x[1] */
        movupd  (%rdx), %xmm0
        movupd  %xmm0, (%rcx)
        jmp     .Ldone

.Lbig:
        /* ---------------- bit-reversal permutation copy ---------------- */
        /* y[rev(j)] = x[j], computed by incrementing the reversed counter.
         * r8  = j (source index, complex)
         * r9  = rev (destination index, complex)
         * r10 = n
         */
        xorq    %r8, %r8
        xorq    %r9, %r9
        movq    %rdi, %r10

.Lbrloop:
        /* copy complex x[r8] -> y[r9] */
        movq    %r8, %rax
        shlq    $4, %rax
        movupd  (%rdx,%rax), %xmm0
        movq    %r9, %rax
        shlq    $4, %rax
        movupd  %xmm0, (%rcx,%rax)

        incq    %r8
        cmpq    %r10, %r8
        je      .Lbrdone

        /* increment reversed counter r9 with carry propagating downward:
         * mask = n >> 1; while (rev & mask) { rev ^= mask; mask >>= 1; }
         * rev |= mask;
         */
        movq    %r10, %r11
        shrq    $1, %r11
.Lbrcarry:
        testq   %r11, %r9
        jz      .Lbrset
        xorq    %r11, %r9
        shrq    $1, %r11
        jmp     .Lbrcarry
.Lbrset:
        orq     %r11, %r9
        jmp     .Lbrloop

.Lbrdone:
        /* ---------------- butterfly stages ----------------
         * h    = half block size (complex), starts at 1, doubles to n/2
         * step = n / (2*h)  -> twiddle index stride
         * for each block start b (stride 2h), for j in [0,h):
         *    u = y[b+j], v = y[b+j+h] * tw[j*step]
         *    y[b+j] = u+v ; y[b+j+h] = u-v
         */
        movq    $1, %r12                /* h */
        movq    %rdi, %r13
        shrq    $1, %r13                /* step = n/2 */

.Lstage:
        /* byte quantities */
        movq    %r12, %r14
        shlq    $4, %r14                /* hb = h*16  (bytes for h complex) */
        movq    %r13, %r15
        shlq    $4, %r15                /* sb = step*16 (twiddle byte stride) */

        movq    %rdi, %rbx
        shlq    $4, %rbx                /* total bytes = n*16 */

        xorq    %rbp, %rbp              /* block base byte offset */

.Lblock:
        xorq    %r8, %r8                /* j byte offset within half block */
        xorq    %r9, %r9                /* twiddle byte offset */

        /* pointers: rax = y + base + j , r11 = rax + hb */
        cmpq    $16, %r14
        jne     .Lj_general

        /* ---- h == 1 : twiddle is 1, no multiply needed ---- */
        leaq    (%rcx,%rbp), %rax
        movupd  (%rax), %xmm0           /* u */
        movupd  16(%rax), %xmm1         /* v */
        movapd  %xmm0, %xmm2
        addpd   %xmm1, %xmm0
        subpd   %xmm1, %xmm2
        movupd  %xmm0, (%rax)
        movupd  %xmm2, 16(%rax)
        jmp     .Lblock_next

.Lj_general:
.Ljloop:
        leaq    (%rcx,%rbp), %rax
        addq    %r8, %rax               /* &y[b+j] */
        leaq    (%rax,%r14), %r11       /* &y[b+j+h] */

        movupd  (%r11), %xmm1           /* v = (vr, vi) */
        movupd  (%rsi,%r9), %xmm3       /* w = (wr, wi) */

        /* complex multiply v*w:
         *   re = vr*wr - vi*wi
         *   im = vr*wi + vi*wr
         */
        movapd  %xmm1, %xmm4
        unpcklpd %xmm1, %xmm4           /* (vr, vr) */
        movapd  %xmm1, %xmm5
        unpckhpd %xmm1, %xmm5           /* (vi, vi) */

        mulpd   %xmm3, %xmm4            /* (vr*wr, vr*wi) */
        shufpd  $1, %xmm3, %xmm3        /* (wi, wr) */
        mulpd   %xmm3, %xmm5            /* (vi*wi, vi*wr) */

        movupd  (%rax), %xmm0           /* u */
        movapd  %xmm4, %xmm6
        subsd   %xmm5, %xmm6            /* low: vr*wr - vi*wi */
        unpckhpd %xmm5, %xmm4           /* high lanes: xmm4 = (vr*wi, vi*wr) */
        movapd  %xmm4, %xmm7
        unpckhpd %xmm7, %xmm7           /* (vi*wr, vi*wr) */
        addsd   %xmm7, %xmm4            /* low of xmm4 = vr*wi + vi*wr */
        unpcklpd %xmm4, %xmm6           /* xmm6 = (re, im) = v*w */

        movapd  %xmm0, %xmm2
        addpd   %xmm6, %xmm0            /* u + vw */
        subpd   %xmm6, %xmm2            /* u - vw */
        movupd  %xmm0, (%rax)
        movupd  %xmm2, (%r11)

        addq    $16, %r8
        addq    %r15, %r9
        cmpq    %r14, %r8
        jne     .Ljloop

.Lblock_next:
        /* advance to next block: base += 2*h*16 */
        leaq    (%rbp,%r14,2), %rbp
        cmpq    %rbx, %rbp
        jb      .Lblock

        /* h *= 2 ; step /= 2 ; loop while h < n */
        addq    %r12, %r12
        shrq    $1, %r13
        cmpq    %rdi, %r12
        jb      .Lstage

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
