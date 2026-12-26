/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * x, y : n interleaved complex numbers (2n doubles), element j is at 2j, 2j+1
 * tw   : n/2 interleaved complex numbers (n doubles)
 *
 *        w(m) = tw[m]          for   0 <= m < n/2
 *             = -tw[m - n/2]   for n/2 <= m < n   (w(0) = 1 for n = 1)
 *
 *        y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
 *
 * The table is the usual one, tw[m] = cos(2*pi*m/n) - i*sin(2*pi*m/n), so
 * w(m) = exp(-2*pi*i*m/n) for every m.  We use a radix-2 decimation in time
 * Cooley-Tukey FFT which only ever needs
 *      w(j * n / len) = tw[j * n / len],   j * n / len <= n/2 - n/len < n/2,
 * i.e. only the first half of the table (tw itself).
 *
 *   phase A : x[] is referenced with a bit reversed index while the first
 *             (length 2) butterfly stage is folded in; this writes y[].
 *   phase B : in-place stages of length 4 .. n; two complex butterflies are
 *             done per 256 bit register (AVX).
 *
 *   %r12 = n, %r13 = tw, %r14 = x, %r15 = y   (the saved arguments)
 *
 * System V AMD64: rd/rsi = n, tw ; rdx/rcx = x, y.  No calls, no AVX-512.
 */

        .text
        .globl  fft
        .type   fft, @function
        .p2align 4
fft:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* n  */
        movq    %rsi, %r13              /* tw (never read unless n >= 4) */
        movq    %rdx, %r14              /* x  */
        movq    %rcx, %r15              /* y  */

        /* ------------------------- n == 1 ------------------------- */
        cmpq    $1, %r12
        jne     .Lphase_a
        vmovupd (%r14), %xmm0
        vmovupd %xmm0, (%r15)
        jmp     .Ldone

/*
 * Phase A ------------------------------------------------------------
 * Bit reversed reading of x with the first butterfly stage folded in:
 *
 *   for (i = 0; i < n/2; ++i) {
 *       q  = reverse of i over log2(n)-1 bits;
 *       u  = x[q],  v = x[q + n/2];
 *       y[2*i] = u + v,  y[2*i+1] = u - v;
 *   }
 *
 * %rcx holds 2*q (the index into the double array), so the reverse walk of q
 * is done with a mask that is scaled by the same factor: initial mask = n/2.
 */
        .p2align 4
.Lphase_a:
        leaq    (%r14, %r12, 8), %r8    /* %r8 = &x[n/2] = x + 8n bytes */
        movq    %r12, %r10
        shrq    $1, %r10                /* mask  = n/2 */
        movq    %r12, %rbx
        shrq    $1, %rbx                /* count = n/2 */
        xorl    %ecx, %ecx              /* reversed index (2 elements) */
        movq    %r15, %rdx              /* destination pointer */

        .p2align 4
.Lpa_loop:
        vmovupd (%r14, %rcx, 8), %xmm0  /* u = x[q]           */
        vmovupd (%r8,  %rcx, 8), %xmm1  /* v = x[q + n/2]     */
        vaddpd  %xmm1, %xmm0, %xmm2     /* u + v              */
        vsubpd  %xmm1, %xmm0, %xmm3     /* u - v              */
        vmovupd %xmm2, (%rdx)
        vmovupd %xmm3, 16(%rdx)
        addq    $32, %rdx               /* two complex numbers */

        /* next bit reversed index: count downwards in reversed order */
        movq    %r10, %rax
.Lpa_rev:
        movq    %rcx, %rsi
        andq    %rax, %rsi
        jz      .Lpa_next
        xorq    %rax, %rcx
        shrq    $1, %rax
        jmp     .Lpa_rev
.Lpa_next:
        xorq    %rax, %rcx

        decq    %rbx
        jnz     .Lpa_loop

/*
 * Phase B ------------------------------------------------------------
 * stages with half = h = 2, 4, ..., n/2   (length len = 2h, blocks = n/len)
 *
 *   for (base = 0; base < n; base += len)
 *       for (j = 0; j < h; j += 2)   // two butterflies per iteration
 *           w0 = tw[j*step], w1 = tw[(j+1)*step],  step = n/len
 *           u = y[base+j .. +1], v = y[base+j+h .. +1]
 *           y[base+j   .. +1] = u + w*v
 *           y[base+j+h .. +1] = u - w*v
 *
 * %r11 = 2*step (twiddle index scaled by 2, used as a scaled index for the
 * second twiddle), %r8 = 16h (byte distance u <-> v), %r9 = h/2 (inner count).
 */
.Lphase_b:
        movq    %r12, %r11
        shrq    $1, %r11                /* 2*step = n/2  (h = 2) */
        movq    $32, %r8                /* 16h = 32      (h = 2) */
        movq    $1, %r9                 /* h/2 = 1               */

        .p2align 4
.Lstage:
        movq    %r12, %rax
        shlq    $3, %rax                /* 8n = 16*(n/2) */
        cmpq    %rax, %r8               /* while (16h <= 16*(n/2)) */
        ja      .Ldone

        movq    %r15, %rbx              /* block base pointer  */
        movq    %r11, %rdi
        shrq    $1, %rdi                /* number of blocks = step */
        movq    %r11, %r10
        shlq    $4, %r10                /* twiddle stride = 32*step bytes */

        .p2align 4
.Lblock:
        movq    %rbx, %rsi              /* u pointer                  */
        movq    %rbx, %rdx
        addq    %r8, %rdx               /* v pointer = u + 16h        */
        movq    %r13, %rcx              /* twiddle pointer = tw       */
        movq    %r9, %rax               /* inner counter = h/2        */

        .p2align 4
.Lbutter:
        /* w = [ tw[j*step] , tw[(j+1)*step] ] (2 complex = 4 doubles) */
        vmovupd (%rcx), %xmm12                  /* first  twiddle       */
        vmovupd (%rcx, %r11, 8), %xmm13         /* second twiddle       */
        vinsertf128 $1, %xmm13, %ymm12, %ymm12  /* -> [w0.re,w0.im,w1.re,w1.im] */

        /* two complex butterflies */
        vmovupd (%rsi), %ymm14                  /* u0,u1                */
        vmovupd (%rdx), %ymm15                  /* v0,v1                */

        /* complex product (w*v) with two AVX shuffles + addsub        */
        vmulpd  %ymm15, %ymm12, %ymm13          /* w*v elementwise      */
        vpermilpd $5, %ymm15, %ymm16            /* v swapped in pairs   */
        vpermilpd $5, %ymm12, %ymm17            /* w swapped in pairs   */
        vmulpd  %ymm16, %ymm17, %ymm18
        vaddsubpd %ymm18, %ymm13, %ymm19        /* Re/Im of w*v         */

        vaddpd  %ymm19, %ymm14, %ymm20          /* u + w*v              */
        vsubpd  %ymm19, %ymm14, %ymm21          /* u - w*v              */
        vmovupd %ymm20, (%rsi)
        vmovupd %ymm21, (%rdx)

        addq    $32, %rsi               /* two complex elements        */
        addq    $32, %rdx
        addq    %r10, %rcx              /* two twiddles further        */
        decq    %rax
        jnz     .Lbutter

        leaq    (%rbx, %r8, 2), %rbx    /* next block: len = 2h complex */
        decq    %rdi
        jnz     .Lblock

        /* next stage: h *= 2, step /= 2                              */
        addq    %r8, %r8
        shrq    $1, %r11
        addq    %r9, %r9
        jmp     .Lstage

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
