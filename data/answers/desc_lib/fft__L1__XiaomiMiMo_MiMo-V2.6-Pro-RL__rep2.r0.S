        .text
        .p2align 4
        .globl  fft
        .type   fft, @function

/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 *   rdi = n      rsi = tw      rdx = x      rcx = y
 *
 * ILV interleaved complex data (2 doubles per complex).
 * Standard radix-2 decimation-in-time FFT with bit-reversed input:
 *
 *   y[rev(i)] = x[i]                                   (bit reversed copy)
 *   for len = 2, 4, ..., n:
 *       step = n / len
 *       for base = 0; base < n; base += len:
 *           for j = 0; j < len/2; ++j:
 *               w = tw[j*step]                        (w(m) = tw[m], m < n/2)
 *               u = y[base+j]
 *               v = y[base+j+len/2] * w
 *               y[base+j]           = u + v
 *               y[base+j+len/2]     = u - v
 *
 * With a correct twiddle table the result is
 *       y[k] = sum_j x[j] * w(j*k mod n)
 */

fft:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15                      /* n                      */
        movq    %rsi, %r14                      /* tw                     */
        movq    %rdx, %r13                      /* x                      */
        movq    %rcx, %r12                      /* y                      */

        cmpq    $1, %r15
        je      .Lcopy1

        /* ---------------------------------------------------------- */
        /*  bit reversal copy:  y[rev(i)] = x[i]                       */
        /*  rev is maintained scaled by 16 (i.e. as a byte offset).    */
        /* ---------------------------------------------------------- */
        xorq    %rbx, %rbx                      /* rev = 0                */
        movq    %r15, %r10
        shrq    $1, %r10
        shlq    $4, %r10                        /* mask0 = (n/2) * 16     */
        movq    %r13, %r11                      /* p = x                  */
        movq    %r15, %rax                      /* iteration counter      */
.Lbrloop:
        vmovupd (%r11), %xmm0
        vmovupd %xmm0, (%r12, %rbx)
        addq    $16, %r11

        movq    %r10, %rdx                      /* m = mask0              */
.Lbrmask:
        movq    %rbx, %rcx
        andq    %rdx, %rcx
        jz      .Lbrfound
        xorq    %rdx, %rbx
        shrq    $1, %rdx
        jmp     .Lbrmask
.Lbrfound:
        xorq    %rdx, %rbx                      /* next reversed index    */

        decq    %rax
        jnz     .Lbrloop

        movq    %r15, %r13
        shlq    $4, %r13                        /* r13 = 16 * n           */
        leaq    (%r12, %r13), %rcx              /* rcx = end of y         */

        /* ---------------------------------------------------------- */
        /*  stage len = 2  (field size 1, w = tw[0])                   */
        /* ---------------------------------------------------------- */
        vmovupd (%r14), %xmm2                   /* w = tw[0]              */
        movq    %r12, %r10
.Ls2loop:
        vmovupd (%r10), %xmm0                   /* u                      */
        vmovupd 16(%r10), %xmm1                 /* v                      */

        /* complex multiply v * w  (128 bit):                          */
        vpermilpd $1, %xmm1, %xmm1, %xmm3       /* vend                  */
        vmulpd  %xmm2, %xmm1, %xmm4             /* [vr*wr, vi*wi]         */
        vmulpd  %xmm2, %xmm3, %xmm5             /* [vi*wr, vr*wi]         */
        vpermilpd $1, %xmm4, %xmm4, %xmm6
        vpermilpd $1, %xmm5, %xmm5, %xmm7
        vsubpd  %xmm6, %xmm4, %xmm8             /* [re, -re]              */
        vaddpd  %xmm7, %xmm5, %xmm9             /* [im,  im]              */
        vblendpd $2, %xmm9, %xmm8, %xmm3        /* v*w                    */

        vaddpd  %xmm3, %xmm0, %xmm4             /* u + v*w                */
        vsubpd  %xmm3, %xmm0, %xmm5             /* u - v*w                */
        vmovupd %xmm4, (%r10)
        vmovupd %xmm5, 16(%r10)

        addq    $32, %r10
        cmpq    %rcx, %r10
        jb      .Ls2loop

        /* ---------------------------------------------------------- */
        /*  stages len = 4, 8, ..., n                                  */
        /*                                                            */
        /*  rbx = 16*len     (block size in bytes)                    */
        /*  rbp = 8*len      (= half * 16, offset of the upper half)   */
        /*  r8  = 16*(n/len) (twiddle byte stride per j)               */
        /*  r10 = block pointer, r11 = twiddle pointer, rcx = y end    */
        /* ---------------------------------------------------------- */
        movq    $64, %rbx                       /* len = 4                */
        movq    $32, %rbp                       /* half = 2               */
        movq    %r15, %r8
        shlq    $2, %r8                         /* tw stride = 4*n        */

.Lstages:
        cmpq    %r13, %rbx                      /* block size > table f size */
        ja      .Ldone

        leaq    (%r8, %r8), %r9                 /* stride for 2 j's        */
        movq    %r12, %r10                      /* block pointer            */
.Lblocks:
        leaq    (%r10, %rbp), %rdx              /* end of the j loop        */
        movq    %r14, %r11                      /* twiddle ptr = tw         */

.Linner2:                                       /* 2 butterflies / it. */
        vmovupd (%r11), %xmm0                   /* w[j]                   */
        vmovupd (%r11, %r8), %xmm1              /* w[j+1]                 */
        vinsertf128 $1, %xmm1, %ymm0, %ymm2     /* W = [w[j], w[j+1]]     */
        vmovupd (%r10), %ymm3                   /* lower half              */
        vmovupd (%r10, %rbp), %ymm4             /* upper half              */

        /* complex multiply of the 2 upper values by W (256 bit)      */
        vmulpd  %ymm2, %ymm4, %ymm5             /* P = hi * W              */
        vpermilpd $5, %ymm4, %ymm4, %ymm6       /* hi swapped within lanes */
        vmulpd  %ymm2, %ymm6, %ymm7             /* Q = hi_sw * W           */
        vpermilpd $5, %ymm5, %ymm5, %ymm8       /* P swapped               */
        vpermilpd $5, %ymm7, %ymm7, %ymm9       /* Q swapped               */
        vsubpd  %ymm8, %ymm5, %ymm10            /* [re, -re, ...]          */
        vaddpd  %ymm9, %ymm7, %ymm11            /* [im,  im, ...]          */
        vblendpd $10, %ymm11, %ymm10, %ymm12    /* hi * W                  */

        vaddpd  %ymm12, %ymm3, %ymm1            /* lo + hi*W               */
        vsubpd  %ymm12, %ymm3, %ymm0            /* lo - hi*W               */
        vmovupd %ymm1, (%r10)
        vmovupd %ymm0, (%r10, %rbp)

        addq    $32, %r10                       /* 2 complexes forward     */
        addq    %r9, %r11                       /* 2 twiddles forward      */
        cmpq    %rdx, %r10
        jb      .Linner2

        addq    %rbp, %r10                      /* next block              */
        cmpq    %rcx, %r10
        jb      .Lblocks

        shlq    $1, %rbx                        /* block *= 2              */
        shlq    $1, %rbp                        /* half  *= 2              */
        shrq    $1, %r8                         /* tw stride /= 2          */
        jmp     .Lstages

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* n == 1 : y[0] = x[0]  (the twiddle table is empty) */
.Lcopy1:
        vmovupd (%r13), %xmm0
        vmovupd %xmm0, (%r12)
        jmp     .Ldone

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
