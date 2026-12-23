/* x86-64 (System V) AVX implementation of iterative radix-2 FFT
 *
 *   void fft(long n, const double *tw, const double *x, double *y)
 *
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Layout: complex j -> real at [2*j], imag at [2*j+1]  (16 bytes per complex)
 */

        .text
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %rbx
        shlq    $4, %rbx                /* rbx = nbytes = n*16        */
        leaq    (%rcx,%rbx), %r14       /* r14 = y + nbytes (end)     */

        /* ---------------- bit reversal permutation ---------------- */
        xorq    %r9, %r9                /* r9  = i*16                 */
        xorq    %r10, %r10              /* r10 = rev(i)*16            */
        movq    %rbx, %r12
        shrq    $1, %r12                /* r12 = nbytes/2 = n*8       */
.Lperm:
        vmovupd (%rdx,%r9), %xmm0
        vmovupd %xmm0, (%rcx,%r10)
        addq    $16, %r9
        cmpq    %rbx, %r9
        jae     .Lpermdone
        movq    %r12, %rax              /* bit = n*8                  */
.Lpu:
        testq   %rax, %r10
        jz      .Lpset
        xorq    %rax, %r10
        shrq    $1, %rax
        jmp     .Lpu
.Lpset:
        orq     %rax, %r10
        jmp     .Lperm
.Lpermdone:

        /* ---------------- butterfly stages ------------------------ */
        movq    $32, %r8                /* lenb = len*16, len = 2     */
        movq    %r12, %r10              /* tstep bytes = (n/len)*16   */

.Louter:
        cmpq    %r8, %rbx
        jb      .Ldone                  /* while lenb <= nbytes       */
        movq    %r8, %r9
        shrq    $1, %r9                 /* halfb = half*16            */
        movq    %rcx, %r11              /* block pointer              */
        cmpq    $16, %r9
        je      .Lstage1

/* ---- generic stage: two butterflies (two j values) per iteration -- */
.Lblock:
        xorq    %rax, %rax              /* j byte offset              */
        xorq    %r12, %r12              /* twiddle byte offset        */
.Lvinner:
        vmovupd (%rsi,%r12), %xmm1              /* w(j)               */
        leaq    (%r12,%r10), %r13
        vinsertf128 $1, (%rsi,%r13), %ymm1, %ymm1 /* w(j+1) in high   */
        vmovddup %ymm1, %ymm2                   /* [wr,wr,wr',wr']    */
        vshufpd $0x0F, %ymm1, %ymm1, %ymm3      /* [wi,wi,wi',wi']    */

        leaq    (%r11,%rax), %r13               /* a                  */
        vmovupd (%r13), %ymm4                   /* a0,a1              */
        vmovupd (%r13,%r9), %ymm5               /* b0,b1              */
        vshufpd $0x05, %ymm5, %ymm5, %ymm6      /* swapped b          */
        vmulpd  %ymm5, %ymm2, %ymm7             /* wr*b               */
        vmulpd  %ymm6, %ymm3, %ymm8             /* wi*swap(b)         */
        vaddsubpd %ymm8, %ymm7, %ymm7           /* t = w*b            */
        vaddpd  %ymm7, %ymm4, %ymm9             /* a + t              */
        vsubpd  %ymm7, %ymm4, %ymm10            /* a - t              */
        vmovupd %ymm9, (%r13)
        vmovupd %ymm10, (%r13,%r9)

        addq    $32, %rax
        leaq    (%r12,%r10,2), %r12
        cmpq    %r9, %rax
        jb      .Lvinner

        addq    %r8, %r11
        cmpq    %r14, %r11
        jb      .Lblock
        jmp     .Lnextlen

/* ---- first stage (len == 2): two blocks per iteration ------------- */
.Lstage1:
        cmpq    $32, %rbx
        je      .Ls1single
        vbroadcastf128 (%rsi), %ymm1
        vmovddup %ymm1, %ymm2                   /* wr x4              */
        vshufpd $0x0F, %ymm1, %ymm1, %ymm3      /* wi x4              */
.Ls1loop:
        vmovupd (%r11), %ymm4                   /* a0,b0              */
        vmovupd 32(%r11), %ymm5                 /* a1,b1              */
        vperm2f128 $0x20, %ymm5, %ymm4, %ymm6   /* A = a0,a1          */
        vperm2f128 $0x31, %ymm5, %ymm4, %ymm7   /* B = b0,b1          */
        vshufpd $0x05, %ymm7, %ymm7, %ymm8
        vmulpd  %ymm7, %ymm2, %ymm9
        vmulpd  %ymm8, %ymm3, %ymm10
        vaddsubpd %ymm10, %ymm9, %ymm9          /* t                  */
        vaddpd  %ymm9, %ymm6, %ymm11            /* A + t              */
        vsubpd  %ymm9, %ymm6, %ymm12            /* A - t              */
        vperm2f128 $0x20, %ymm12, %ymm11, %ymm4
        vperm2f128 $0x31, %ymm12, %ymm11, %ymm5
        vmovupd %ymm4, (%r11)
        vmovupd %ymm5, 32(%r11)
        addq    $64, %r11
        cmpq    %r14, %r11
        jb      .Ls1loop
        jmp     .Lnextlen

.Ls1single:                                     /* n == 2             */
        vmovupd (%rsi), %xmm1
        vmovddup %xmm1, %xmm2
        vshufpd $0x03, %xmm1, %xmm1, %xmm3
        vmovupd (%r11), %xmm4
        vmovupd 16(%r11), %xmm5
        vshufpd $0x01, %xmm5, %xmm5, %xmm6
        vmulpd  %xmm5, %xmm2, %xmm7
        vmulpd  %xmm6, %xmm3, %xmm8
        vaddsubpd %xmm8, %xmm7, %xmm7
        vaddpd  %xmm7, %xmm4, %xmm9
        vsubpd  %xmm7, %xmm4, %xmm10
        vmovupd %xmm9, (%r11)
        vmovupd %xmm10, 16(%r11)

.Lnextlen:
        shlq    $1, %r8
        shrq    $1, %r10
        jmp     .Louter

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   fft, .-fft
        .section        .note.GNU-stack,"",@progbits
