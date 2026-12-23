/* call-id: 510435 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *
 * rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Iterative radix-2 decimation-in-time FFT.
 *  1. Copy x into y applying the bit-reversal permutation.
 *  2. For half-size h = 1, 2, 4, ... n/2 combine pairs; the twiddle
 *     factor for index j of a block of size 2h is
 *         e^(-2*pi*i*j/(2h)) = tw[j * (n/(2h))]
 *     which is a strided walk through the supplied table.
 */

        .text
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %r8               /* r8 = y */
        cmpq    $1, %rdi
        jne     .Lbitrev

        /* n == 1: just copy the single complex value */
        movsd   (%rdx), %xmm0
        movsd   8(%rdx), %xmm1
        movsd   %xmm0, (%r8)
        movsd   %xmm1, 8(%r8)
        jmp     .Ldone

/* ------------------------------------------------------------------ */
/* Bit-reversal copy: for j in [0,n): y[rev(j)] = x[j]                */
/* rev is computed incrementally: standard "add high bit with carry   */
/* propagating downwards" trick.                                      */
/* ------------------------------------------------------------------ */
.Lbitrev:
        xorq    %rax, %rax              /* j   = 0 */
        xorq    %rbx, %rbx              /* rev = 0 */
        movq    %rdi, %r9
        shrq    $1, %r9                 /* r9 = n/2 (top bit mask) */

.Lbrloop:
        /* y[2*rev] = x[2*j], y[2*rev+1] = x[2*j+1] */
        movq    %rax, %r10
        shlq    $4, %r10                /* byte offset of x[j] */
        movq    %rbx, %r11
        shlq    $4, %r11                /* byte offset of y[rev] */
        movsd   (%rdx,%r10), %xmm0
        movsd   8(%rdx,%r10), %xmm1
        movsd   %xmm0, (%r8,%r11)
        movsd   %xmm1, 8(%r8,%r11)

        incq    %rax
        cmpq    %rdi, %rax
        jae     .Lbrdone

        /* rev = increment of reversed counter */
        movq    %r9, %r12               /* bit = n/2 */
.Lbrcarry:
        testq   %r12, %rbx
        je      .Lbrset
        xorq    %r12, %rbx              /* clear this bit */
        shrq    $1, %r12                /* move to next lower bit */
        jmp     .Lbrcarry
.Lbrset:
        orq     %r12, %rbx
        jmp     .Lbrloop

.Lbrdone:

/* ------------------------------------------------------------------ */
/* Butterfly stages.                                                  */
/*   h    : half block size            (r12)                          */
/*   step : n / (2h) = twiddle stride  (r13)                          */
/* ------------------------------------------------------------------ */
        movq    $1, %r12                /* h = 1 */
        movq    %rdi, %r13
        shrq    $1, %r13                /* step = n/2 */

.Lstage:
        /* ---------- special case h == 1: twiddle is always 1 ------- */
        cmpq    $1, %r12
        jne     .Lstage_general

        /* for i = 0, 2, 4, ... n-1 (blocks of 2 complex numbers)
         *   a = y[i], b = y[i+1]
         *   y[i] = a + b ; y[i+1] = a - b
         */
        xorq    %rax, %rax              /* byte offset into y */
        movq    %rdi, %r14
        shlq    $4, %r14                /* total bytes = 16*n */
.Lh1loop:
        movupd  (%r8,%rax), %xmm0       /* a (re,im) */
        movupd  16(%r8,%rax), %xmm1     /* b (re,im) */
        movapd  %xmm0, %xmm2
        addpd   %xmm1, %xmm0
        subpd   %xmm1, %xmm2
        movupd  %xmm0, (%r8,%rax)
        movupd  %xmm2, 16(%r8,%rax)
        addq    $32, %rax
        cmpq    %r14, %rax
        jb      .Lh1loop
        jmp     .Lstage_next

/* ---------- general stage, h >= 2 --------------------------------- */
.Lstage_general:
        /* rbp = block base index (in complex elements) */
        xorq    %rbp, %rbp
        movq    %r12, %r15
        addq    %r12, %r15              /* r15 = 2h = block size */

.Lblock:
        /* rbx = j (0 .. h-1), rax = twiddle index = j*step */
        xorq    %rbx, %rbx
        xorq    %rax, %rax

        /* r9  = byte address of y[rbp + j]      (lower half) */
        movq    %rbp, %r9
        shlq    $4, %r9
        addq    %r8, %r9
        /* r10 = byte address of y[rbp + h + j]  (upper half) */
        movq    %r12, %r10
        shlq    $4, %r10
        addq    %r9, %r10

        /* r11 = byte address of tw[0], stride r14 = 16*step */
        movq    %rsi, %r11
        movq    %r13, %r14
        shlq    $4, %r14

.Lbfly:
        /* load twiddle w = (wr, wi) */
        movsd   (%r11), %xmm4           /* wr */
        movsd   8(%r11), %xmm5          /* wi */

        /* load b = (br, bi) from upper half */
        movsd   (%r10), %xmm2           /* br */
        movsd   8(%r10), %xmm3          /* bi */

        /* t = w * b :
         *   tr = wr*br - wi*bi
         *   ti = wr*bi + wi*br
         */
        movapd  %xmm4, %xmm6
        mulsd   %xmm2, %xmm6            /* wr*br */
        movapd  %xmm5, %xmm7
        mulsd   %xmm3, %xmm7            /* wi*bi */
        subsd   %xmm7, %xmm6            /* tr */

        movapd  %xmm4, %xmm7
        mulsd   %xmm3, %xmm7            /* wr*bi */
        movapd  %xmm5, %xmm1
        mulsd   %xmm2, %xmm1            /* wi*br */
        addsd   %xmm1, %xmm7            /* ti */

        /* load a = (ar, ai) from lower half */
        movsd   (%r9), %xmm0            /* ar */
        movsd   8(%r9), %xmm1           /* ai */

        /* lower = a + t, upper = a - t */
        movapd  %xmm0, %xmm2
        movapd  %xmm1, %xmm3
        addsd   %xmm6, %xmm0
        addsd   %xmm7, %xmm1
        subsd   %xmm6, %xmm2
        subsd   %xmm7, %xmm3

        movsd   %xmm0, (%r9)
        movsd   %xmm1, 8(%r9)
        movsd   %xmm2, (%r10)
        movsd   %xmm3, 8(%r10)

        addq    $16, %r9
        addq    $16, %r10
        addq    %r14, %r11              /* advance twiddle by step */
        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Lbfly

        /* next block */
        addq    %r15, %rbp              /* base += 2h */
        cmpq    %rdi, %rbp
        jb      .Lblock

.Lstage_next:
        shlq    $1, %r12                /* h *= 2 */
        shrq    $1, %r13                /* step /= 2 */
        cmpq    %rdi, %r12
        jb      .Lstage

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
