/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * System V AMD64:  rdi = n,  rsi = tw,  rdx = x,  rcx = y
 *
 * Radix-2 decimation-in-time FFT.  The output buffer y is used as the
 * work space: x is copied into y in bit-reversed order and the butterfly
 * stages are then carried out in place.
 *
 * Only SSE2 / AVX (VEX encoded) instructions are used.
 */

        .text
        .globl  fft
        .type   fft, @function
        .p2align 4
fft:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        cmpq    $1, %rdi
        ja      .Lf_ge2

        /* n == 1 : y[0] = x[0] */
        vmovupd (%rdx), %xmm0
        vmovupd %xmm0, (%rcx)
        vzeroupper
        jmp     .Lf_ret

.Lf_ge2:
        cmpq    $2, %rdi
        ja      .Lf_main

        /* n == 2 : y[0] = x[0]+x[1] , y[1] = x[0]-x[1] */
        vmovupd (%rdx), %xmm0
        vmovupd 16(%rdx), %xmm1
        vaddpd  %xmm1, %xmm0, %xmm2
        vsubpd  %xmm1, %xmm0, %xmm3
        vmovupd %xmm2, (%rcx)
        vmovupd %xmm3, 16(%rcx)
        vzeroupper
        jmp     .Lf_ret

.Lf_main:
        movq    %rdi, %r8              /* r8  = n                        */
        movq    %rdi, %rbx
        shlq    $4, %rbx               /* rbx = 16*n  = array size in B  */
        movq    %rbx, %r15
        shrq    %r15                   /* r15 = 8*n                      */

        /* --------------------------------------------------------- */
        /* bit-reversed copy:  y[i] = x[rev(i)]                       */
        /* two complex values per iteration:                          */
        /*    i      (< n/2)  <-  rev(i)    (which is always even)    */
        /*    i+n/2           <-  rev(i)+1                            */
        /* I = 2*i (double index of dest), J = 2*rev(i) (src)         */
        /* --------------------------------------------------------- */
        xorq    %r9, %r9               /* I = 0                        */
        xorq    %r10, %r10             /* J = 0                        */
.Lf_brc:
        leaq    (%rdx,%r10,8), %rax
        vmovupd (%rax), %xmm0          /* x[rev(i)]   */
        vmovupd 16(%rax), %xmm1        /* x[rev(i)+1] */
        leaq    (%rcx,%r9,8), %rax
        vmovupd %xmm0, (%rax)          /* y[i]        */
        vmovupd %xmm1, (%rax,%r15,1)   /* y[i+n/2]    */

        /* advance J to the next bit-reversed index */
        movq    %r8, %r11              /* M = n                       */
.Lf_bri:
        testq   %r11, %r11
        jz      .Lf_brd
        cmpq    %r11, %r10             /* J ? M                       */
        jb      .Lf_bra
        subq    %r11, %r10
        shrq    %r11
        jmp     .Lf_bri
.Lf_bra:
        addq    %r11, %r10
.Lf_brd:
        addq    $2, %r9
        cmpq    %r8, %r9
        jb      .Lf_brc

        /* --------------------------------------------------------- */
        /* butterfly stages                                          */
        /*   r12 = 16*len   (block size in bytes, len = 2,4,..,n)     */
        /*   r13 = 8*len    (distance a -> b in bytes)               */
        /*   r14 = 16*n/len (byte stride of the twiddle per k)       */
        /* --------------------------------------------------------- */
        movl    $32, %r12d
        movl    $16, %r13d
        movq    %rbx, %r14
        shrq    %r14

.Lf_stg:
        cmpq    %rbx, %r12
        ja      .Lf_done
        xorq    %r9, %r9               /* byte offset of current block */
        cmpq    $32, %r12
        je      .Lf_len2

        /* ---- stage with len >= 4 : two butterflies per iteration ---- */
.Lf_blk:
        leaq    (%rcx,%r9), %r10       /* pa                          */
        leaq    (%r10,%r13), %r11      /* pb                          */
        leaq    (%r10,%r13), %r15      /* end of the k loop           */
        movq    %rsi, %r8              /* twiddle pointer             */
.Lf_k:
        vmovupd (%r8), %xmm0           /* w0 = tw[k*step]             */
        vmovupd (%r8,%r14,1), %xmm1    /* w1 = tw[(k+1)*step]         */
        vinsertf128 $1, %xmm1, %ymm0, %ymm0    /* W = [w0 , w1]      */
        vmovupd (%r10), %ymm2          /* A = [a0 , a1]               */
        vmovupd (%r11), %ymm3          /* B = [b0 , b1]               */

        /* t = W * B  (interleaved complex multiply)                 */
        vmovddup %ymm3, %ymm4          /* [bre , bre]                 */
        vpermilpd $0xF, %ymm3, %ymm5   /* [bim , bim]                 */
        vpermilpd $0x5, %ymm0, %ymm6   /* [wim , wre]                 */
        vmulpd   %ymm4, %ymm0, %ymm7   /* P1 = Bre*W                  */
        vmulpd   %ymm5, %ymm6, %ymm8   /* P2 = Bim*W'                 */
        vaddsubpd %ymm8, %ymm7, %ymm9  /* t  = P1 addsub P2           */

        vaddpd  %ymm9, %ymm2, %ymm4    /* a + t                       */
        vsubpd  %ymm9, %ymm2, %ymm5    /* a - t                       */
        vmovupd %ymm4, (%r10)
        vmovupd %ymm5, (%r11)

        addq    $32, %r10
        addq    $32, %r11
        leaq    (%r8,%r14,2), %r8
        cmpq    %r15, %r10
        jb      .Lf_k

        addq    %r12, %r9
        cmpq    %rbx, %r9
        jb      .Lf_blk
        jmp     .Lf_nxt

        /* ---- stage with len == 2 : twiddle is 1, only a+b / a-b ---- */
.Lf_len2:
        movq    %rcx, %r10
        leaq    (%rcx,%rbx), %r15
.Lf_len2l:
        vmovupd (%r10), %ymm0          /* [a , b]                     */
        vmovupd 32(%r10), %ymm1        /* [c , d]                     */
        vperm2f128 $0x20, %ymm1, %ymm0, %ymm2   /* [a , c]            */
        vperm2f128 $0x31, %ymm1, %ymm0, %ymm3   /* [b , d]            */
        vaddpd  %ymm3, %ymm2, %ymm4    /* [a+b , c+d]                 */
        vsubpd  %ymm3, %ymm2, %ymm5    /* [a-b , c-d]                 */
        vperm2f128 $0x20, %ymm5, %ymm4, %ymm6   /* [a+b , a-b]        */
        vperm2f128 $0x31, %ymm5, %ymm4, %ymm7   /* [c+d , c-d]        */
        vmovupd %ymm6, (%r10)
        vmovupd %ymm7, 32(%r10)
        addq    $64, %r10
        cmpq    %r15, %r10
        jb      .Lf_len2l

        /* ---- next stage ---- */
.Lf_nxt:
        addq    %r12, %r12             /* len  *= 2  (bytes)          */
        addq    %r13, %r13
        shrq    %r14                   /* twiddle stride halved       */
        jmp     .Lf_stg

.Lf_done:
        vzeroupper
.Lf_ret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
