/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * x, y : n interleaved complex numbers (2n doubles each)
 * tw   : n/2 interleaved complex numbers (n doubles):
 *
 *        w(m) = tw[m]         0   <= m < n/2
 *        w(m) = -tw[m-n/2]   n/2 <= m < n      (w(0) = 1 when n = 1)
 *
 *        y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
 *
 * Radix-2 decimation-in-time Cooley-Tukey FFT.  A stage of length len uses
 * the twiddles w(j*n/len) with 0 <= j < len/2, i.e. indices
 * j*n/len <= (len/2-1)*n/len < n/2, so only the first half of the table,
 * tw[0 .. n/2-1], is ever read (that is exactly the part where w(m)=tw(m)).
 *
 *   phase A : bit reversed reading of x[] with the length-2 butterfly
 *             stage folded into the copy; writes y[].
 *   phase B : in-place stages of length 4 .. n; two complex butterflies
 *             (one AVX pair) per iteration.
 *
 * %r12 = n, %r13 = tw, %r14 = x, %r15 = y.   AVX only (ymm0..ymm15),
 * no AVX-512, no external calls.
 */

        .text
        .globl  fft
        .type   fft, @function
        .p2align 4
fft:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* n  */
        movq    %rsi, %r13              /* tw */
        movq    %rdx, %r14              /* x  */
        movq    %rcx, %r15              /* y  */

        /* -------------------------- n == 1 ------------------------- */
        cmpq    $1, %r12
        jne     .Lphase_a
        vmovupd (%r14), %xmm0           /* y[0] = x[0] * w(0) = x[0]    */
        vmovupd %xmm0, (%r15)
        jmp     .Ldone

/*
 * Phase A ----------------------------------------------------------
 *
 *   for (i = 0; i < n/2; ++i) {
 *       q = reverse_bits(i, log2(n)-1);
 *       u = x[q], v = x[q + n/2];
 *       y[2*i]   = u + v;
 *       y[2*i+1] = u - v;
 *   }
 *
 * This is a bit-reversed copy of x into y with the first (length 2)
 * butterfly stage folded into it, so that y[] is exactly what a normal
 * DIT pipeline needs to continue with length 4.
 *
 * %rcx = 2*q (the doubled complex index, used with scale 8), %r10 is the
 * ripple mask used for incrementing q in bit-reversed (that is: reversed
 * bit) order.
 */
        .p2align 4
.Lphase_a:
        movq    %r12, %rbx
        shrq    $1, %rbx                /* iterations = n/2            */
        movq    %r12, %r10
        shrq    $1, %r10                /* ripple mask starts at n/2   */
        leaq    (%r14, %r12, 8), %r8    /* &x[n/2] = x + 8n bytes      */
        xorl    %ecx, %ecx              /* 2*q = 0                     */
        movq    %r15, %rdx              /* write pointer               */

        .p2align 4
.Lpa_loop:
        vmovupd (%r14, %rcx, 8), %xmm0  /* u = x[q]                    */
        vmovupd (%r8,  %rcx, 8), %xmm1  /* v = x[q + n/2]              */
        vaddpd  %xmm1, %xmm0, %xmm2     /* u + v                       */
        vsubpd  %xmm1, %xmm0, %xmm3     /* u - v                       */
        vmovupd %xmm2, (%rdx)
        vmovupd %xmm3, 16(%rdx)
        addq    $32, %rdx

        /* advance 2*q in bit reversed order: ripple carry downwards    */
        movq    %r10, %rax
.Lpa_carry:
        testq   %rax, %rcx
        jz      .Lpa_no_carry
        xorq    %rax, %rcx
        shrq    $1, %rax
        jmp     .Lpa_carry
.Lpa_no_carry:
        xorq    %rax, %rcx

        decq    %rbx
        jnz     .Lpa_loop

/*
 * Phase B ----------------------------------------------------------
 *
 *   for (h = 2; h < n; h *= 2) {              len = 2h
 *       step = n/len;
 *       for (base = 0; base < n; base += len) {
 *           for (j = 0; j < h; j += 2) {      two butterflies
 *               w0 = tw[(j  )*step];
 *               w1 = tw[(j+1)*step];
 *               U  = y[base+j .. j+1];
 *               V  = y[base+j+h .. j+h+1];
 *               T  = complex_product(V, [w0, w1]);
 *               y[base+j .. j+1]     = U + T;
 *               y[base+j+h .. j+h+1] = U - T;
 *           }
 *       }
 *   }
 *
 *   %r11 = h, %rbx = 16*h, %r10 = 32*step, %r9 = 16*step, %rdx = y+16n
 */
        .p2align 4
.Lphase_b:
        vmovupd .Lsmask(%rip), %ymm0    /* [0x8000..,0] in each lane   */
        movq    %r12, %rdx
        shlq    $4, %rdx
        addq    %r15, %rdx              /* y_end = y + 16*n            */
        movq    $2, %r11                /* h = 2                       */
        movq    $32, %rbx               /* 16*h = 32                   */
        movq    %r12, %r10
        shlq    $3, %r10                /* 32*step = 8*n  (h = 2)      */

        .p2align 4
.Lstage:
        cmpq    %r12, %r11              /* while (h < n)               */
        jge     .Ldone

        movq    %r10, %r9
        shrq    $1, %r9                 /* 16*step                      */
        movq    %r15, %rbp              /* base pointer                 */

        .p2align 4
.Lblock:
        cmpq    %rdx, %rbp
        jae     .Lstagedone

        movq    %rbp, %rcx              /* u pointer                    */
        leaq    (%rbx, %rcx), %rsi      /* v pointer = u + 16h          */
        movq    %r13, %rax              /* twiddle pointer              */
        movq    %r11, %rdi
        shrq    $1, %rdi                /* iterations = h/2             */

        .p2align 4
.Lbutter:
        /* w = [ tw[j*step] , tw[(j+1)*step] ]  -> [w0.re,w0.im,w1.re,w1.im] */
        vmovupd (%rax), %xmm12
        vmovupd (%rax, %r9), %xmm13
        vinsertf128 $1, %xmm13, %ymm12, %ymm12

        vmovupd (%rcx), %ymm14          /* U = y[base+j .. j+1]         */
        vmovupd (%rsi), %ymm15          /* V = y[base+j+h .. j+h+1]     */

        /* T = V * W  (two complex products):
         *   Wf = [-w.im, w.re]
         *   T  = [v.re,v.re]*W + [v.im,v.im]*Wf
         */
        vpermilpd $5,  %ymm12, %ymm13   /* swap wr,wi                   */
        vxorpd    %ymm0, %ymm13, %ymm13 /* -> [-wi, wr]                 */
        vpermilpd $0,  %ymm15, %ymm10   /* (v.re, v.re)                 */
        vpermilpd $15, %ymm15, %ymm11   /* (v.im, v.im)                 */
        vmulpd    %ymm12, %ymm10, %ymm10
        vmulpd    %ymm13, %ymm11, %ymm11
        vaddpd    %ymm11, %ymm10, %ymm10/* T                            */

        vaddpd    %ymm10, %ymm14, %ymm11/* U + T                       */
        vsubpd    %ymm10, %ymm14, %ymm12/* U - T                       */
        vmovupd   %ymm11, (%rcx)
        vmovupd   %ymm12, (%rsi)

        addq    $32, %rcx
        addq    $32, %rsi
        addq    %r10, %rax              /* next pair of twiddles        */
        decq    %rdi
        jnz     .Lbutter

        leaq    (%rbp, %rbx, 2), %rbp   /* next block: 32h = 16*len     */
        jmp     .Lblock

.Lstagedone:
        addq    %r11, %r11              /* h *= 2                       */
        addq    %rbx, %rbx              /* 16*h *= 2                    */
        shrq    $1, %r10                /* 32*step /= 2                 */
        jmp     .Lstage

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   fft, .-fft

        .section .rodata
        .p2align 5
.Lsmask:
        .quad   0x8000000000000000
        .quad   0
        .quad   0x8000000000000000
        .quad   0

        .section .note.GNU-stack,"",@progbits
