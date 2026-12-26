/* x86-64 System V:  void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 * Radix-2 decimation-in-time FFT, AVX (no AVX-512).
 */
        .text
        .globl  fft
        .type   fft, @function
        .align  16
fft:
        cmpq    $1, %rdi
        jne     .Lbig
        /* n == 1: y[0] = x[0] */
        vmovupd (%rdx), %xmm0
        vmovupd %xmm0, (%rcx)
        ret

.Lbig:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

/* ---------------- bit-reversal permuted copy: y[i] = x[rev(i)] ------------- */
        xorl    %r8d, %r8d              /* i = 0                              */
        xorl    %r9d, %r9d              /* j = rev(i) = 0                     */
.Lcopy:
        movq    %r9, %r10
        shlq    $4, %r10                /* byte offset of x[j]                */
        vmovupd (%rdx,%r10), %xmm0
        movq    %r8, %r11
        shlq    $4, %r11                /* byte offset of y[i]                */
        vmovupd %xmm0, (%rcx,%r11)
        incq    %r8
        cmpq    %rdi, %r8
        jae     .Lcopydone
        /* reversed-order increment of j */
        movq    %rdi, %r10
        shrq    $1, %r10                /* k = n/2                            */
.Lbrev:
        cmpq    %r10, %r9
        jb      .Lbrevdone              /* while (k <= j)                     */
        subq    %r10, %r9
        shrq    $1, %r10
        jmp     .Lbrev
.Lbrevdone:
        addq    %r10, %r9
        jmp     .Lcopy
.Lcopydone:

        movq    %rdi, %rax
        shlq    $4, %rax
        leaq    (%rcx,%rax), %r14       /* r14 = y + 16*n  (end pointer)      */

/* ---------------- stage L = 2 (trivial twiddle) ---------------------------- */
        movq    %rcx, %r11              /* p = y                              */
        .align  16
.Ls2:
        vmovupd (%r11), %ymm0                   /* [ a , b ]                  */
        vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   /* [ b , a ]                  */
        vaddpd  %ymm1, %ymm0, %ymm2             /* [ a+b , b+a ]              */
        vsubpd  %ymm1, %ymm0, %ymm3             /* [ a-b , b-a ]              */
        vperm2f128 $0x20, %ymm3, %ymm2, %ymm0   /* [ a+b , a-b ]              */
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        cmpq    %r14, %r11
        jb      .Ls2

/* ---------------- stages L = 4, 8, ... , n --------------------------------- *
 * r8  = half = L/2            (complex elements)
 * r9  = twiddle byte stride = 16*(n/L)
 * r10 = 16*half               (byte distance u -> v)
 * rbx = 2*r9                  (twiddle advance for 2 butterflies)
 * r11 = block base pointer
 * r12 = u pointer, r13 = twiddle pointer, r15 = u end pointer
 */
        movl    $2, %r8d                /* half = 2  (L = 4)                  */
        movq    %rdi, %r9
        shlq    $2, %r9                 /* 16*(n/4) = 4*n                     */
.Lstage:
        leaq    (%r8,%r8), %rax         /* L = 2*half                         */
        cmpq    %rdi, %rax
        ja      .Ldone                  /* done when L > n                    */

        movq    %r8, %r10
        shlq    $4, %r10                /* 16*half                            */
        leaq    (%r9,%r9), %rbx         /* 2 * twiddle stride                 */
        movq    %rcx, %r11              /* block base = y                     */
        .align  16
.Lblock:
        movq    %r11, %r12              /* u  = block base                    */
        leaq    (%r11,%r10), %r15       /* u end = block base + 16*half       */
        movq    %rsi, %r13              /* tp = tw                            */
        .align  16
.Linner:
        /* load two twiddles: [wr0,wi0] and [wr1,wi1] */
        vmovupd (%r13), %xmm1
        vinsertf128 $1, (%r13,%r9), %ymm1, %ymm1
        vpermilpd $0x00, %ymm1, %ymm2           /* [wr0,wr0,wr1,wr1]          */
        vpermilpd $0x0f, %ymm1, %ymm3           /* [wi0,wi0,wi1,wi1]          */

        vmovupd (%r12,%r10), %ymm0              /* v = [vr0,vi0,vr1,vi1]      */
        vmulpd  %ymm0, %ymm2, %ymm4             /* [wr*vr, wr*vi, ...]        */
        vpermilpd $0x05, %ymm0, %ymm0           /* [vi0,vr0,vi1,vr1]          */
        vmulpd  %ymm0, %ymm3, %ymm5             /* [wi*vi, wi*vr, ...]        */
        vaddsubpd %ymm5, %ymm4, %ymm4           /* t = w*v                    */

        vmovupd (%r12), %ymm6                   /* u                          */
        vaddpd  %ymm4, %ymm6, %ymm7             /* u + t                      */
        vsubpd  %ymm4, %ymm6, %ymm8             /* u - t                      */
        vmovupd %ymm7, (%r12)
        vmovupd %ymm8, (%r12,%r10)

        addq    $32, %r12
        addq    %rbx, %r13
        cmpq    %r15, %r12
        jb      .Linner

        leaq    (%r11,%r10,2), %r11             /* block += L                 */
        cmpq    %r14, %r11
        jb      .Lblock

        addq    %r8, %r8                        /* half *= 2                  */
        shrq    $1, %r9                         /* twiddle stride /= 2        */
        jmp     .Lstage

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
