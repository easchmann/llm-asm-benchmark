/*
 * fft - radix-2 decimation-in-time FFT using precomputed twiddle factors.
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n (power of 2, >= 1)
 *   rsi = tw  : n/2 complex twiddles, tw[m] = e^(-2*pi*i*m/n), interleaved
 *   rdx = x   : n complex inputs, interleaved
 *   rcx = y   : n complex outputs, interleaved
 *
 * Algorithm:
 *   1. Copy x into y in bit-reversed order.
 *   2. Iterative Cooley-Tukey butterflies.  Stage size m = 2,4,...,n;
 *      butterfly (a,b=a+m/2) uses twiddle tw[k*(n/m)] = e^(-2*pi*i*k/m):
 *          t       = b * w
 *          y[a]    = y[a] + t
 *          y[b]    = y[a] - t
 *
 * Uses only SSE2 packed-double instructions.
 */
        .text
        .globl  fft
        .type   fft, @function
fft:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* rdi = n, rsi = tw, rbx = x, rcx = y */
        mov     %rdx, %rbx              /* x */
        mov     %rdi, %r10
        shl     $4, %r10                /* r10 = 16*n = byte size of y */

        /* r11 = log2(n) */
        xor     %r11, %r11
        mov     %rdi, %rax
.Lcount:
        shr     $1, %rax
        jz      .Lcounted
        inc     %r11
        jmp     .Lcount
.Lcounted:

        /* ---- bit-reversed copy: y[bitrev(j)] = x[j] ---- */
        xor     %r8, %r8                /* j = 0 */
.Lcopy:
        xor     %r9, %r9                /* rev = 0 */
        mov     %r8, %rax               /* value to reverse */
        mov     %r11, %rdx              /* bit counter */
        test    %r11, %r11
        jz      .Lrevdone
.Lrev:
        shr     $1, %rax
        adc     %r9, %r9                /* rev = rev*2 + carry */
        dec     %rdx
        jnz     .Lrev
.Lrevdone:
        lea     (%r8,%r8), %rax         /* element index 2*j */
        movupd  (%rbx,%rax,8), %xmm0    /* x[j] = (re, im) */
        lea     (%r9,%r9), %rax         /* element index 2*rev */
        movupd  %xmm0, (%rcx,%rax,8)    /* y[bitrev(j)] */
        inc     %r8
        cmp     %rdi, %r8
        jb      .Lcopy

        /* ---- FFT stages: m = 2, 4, 8, ..., n ---- */
        mov     $2, %r12                /* m */
.Lstage:
        cmp     %rdi, %r12
        ja      .Ldone
        mov     %r12, %r13
        shr     $1, %r13                /* r13 = half = m/2 */
        mov     %r12, %rbx
        shl     $4, %rbx                /* rbx = 16*m (block stride, bytes) */
        mov     %r13, %r11
        shl     $4, %r11                /* r11 = 16*half (bytes) */
        mov     %rdi, %rax
        xor     %edx, %edx
        div     %r12
        mov     %rax, %r14              /* r14 = step = n/m (twiddle stride) */
        xor     %r15, %r15              /* k = 0 */
.Lk:
        /* load twiddle w = tw[k*step] */
        mov     %r15, %rax
        imul    %r14, %rax              /* t = k*step */
        shl     $4, %rax                /* byte offset 16*t */
        movupd  (%rsi,%rax), %xmm0      /* (wr, wi) */
        movapd  %xmm0, %xmm1
        unpcklpd %xmm0, %xmm0           /* xmm0 = (wr, wr) */
        unpckhpd %xmm1, %xmm1           /* xmm1 = (wi, wi) */

        mov     %r15, %r8
        shl     $4, %r8                 /* r8 = byte offset of a = 16*k */
        mov     %r8, %r9
        add     %r11, %r9               /* r9 = byte offset of b = a + 16*half */

.Lbfly:
        /* v = y[b] */
        movupd  (%rcx,%r9), %xmm2       /* xmm2 = (vr, vi) */
        movapd  %xmm2, %xmm3
        movhlps %xmm2, %xmm3            /* xmm3 = (vi, vi) */
        movlhps %xmm2, %xmm3            /* xmm3 = (vi, vr) */
        mulpd   %xmm0, %xmm2            /* P = (vr*wr, vi*wr) */
        mulpd   %xmm1, %xmm3            /* Q = (vi*wi, vr*wi) */
        movapd  %xmm2, %xmm4
        addpd   %xmm3, %xmm4            /* D = (P0+Q0, P1+Q1) */
        subpd   %xmm3, %xmm2            /* C = (P0-Q0, P1-Q1) */
        shufpd  $2, %xmm4, %xmm2        /* t = (C0, D1)
                                           = (vr*wr - vi*wi, vr*wi + vi*wr) */

        /* u = y[a];  y[a] = u + t;  y[b] = u - t */
        movupd  (%rcx,%r8), %xmm5       /* xmm5 = u */
        movapd  %xmm5, %xmm6
        addpd   %xmm2, %xmm5            /* u + t */
        subpd   %xmm2, %xmm6            /* u - t */
        movupd  %xmm5, (%rcx,%r8)
        movupd  %xmm6, (%rcx,%r9)

        add     %rbx, %r8               /* next block */
        add     %rbx, %r9
        cmp     %r10, %r8
        jb      .Lbfly

        inc     %r15
        cmp     %r13, %r15
        jb      .Lk

        add     %r12, %r12              /* m *= 2 */
        jmp     .Lstage

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   fft, .-fft
