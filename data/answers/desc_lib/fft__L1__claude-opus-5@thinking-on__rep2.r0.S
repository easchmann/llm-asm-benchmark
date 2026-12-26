/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 *   rdi = n       (power of two, >= 1)
 *   rsi = tw      (n/2 complex twiddles, interleaved)
 *   rdx = x       (n complex inputs, interleaved)
 *   rcx = y       (n complex outputs, interleaved)
 *
 * Computes  y[k] = sum_j x[j] * w(j*k mod n)   with
 *   w(m) = tw[m]            for  0   <= m < n/2
 *   w(m) = -tw[m - n/2]     for  n/2 <= m < n
 *
 * Algorithm: in-place iterative radix-2 decimation-in-time Cooley-Tukey.
 *   - the bit-reversal permutation copy x -> y is fused with the first
 *     (twiddle-free) butterfly stage
 *   - every following stage (len = 4, 8, ... n) uses the twiddle table with
 *     stride step = n/len, i.e.  W_len^k = tw[k*(n/len)]; the largest index
 *     used is n/2 - n/len < n/2, so the table is always read directly and the
 *     sign-flipped half is never needed.
 *   - butterflies are done two complex numbers at a time with AVX
 *     (vmulpd / vaddsubpd complex multiply, no FMA, no AVX-512)
 */

        .text
        .globl  fft
        .type   fft, @function
fft:
        cmp     $2, %rdi
        jg      .Lgen
        je      .Ln2

/* ---------------- n == 1 : y[0] = x[0] ---------------- */
        vmovupd (%rdx), %xmm0
        vmovupd %xmm0, (%rcx)
        ret

/* ---------------- n == 2 : single butterfly ----------- */
.Ln2:
        vmovupd (%rdx), %xmm0
        vmovupd 16(%rdx), %xmm1
        vaddpd  %xmm1, %xmm0, %xmm2
        vsubpd  %xmm1, %xmm0, %xmm3
        vmovupd %xmm2, (%rcx)
        vmovupd %xmm3, 16(%rcx)
        ret

/* ---------------- n >= 4 ------------------------------ */
.Lgen:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

/*
 * Stage 1 fused with the bit reversal.
 *
 * For j = 0 .. n/2-1 let p = rev_lg(j) (reversal in lg = log2(n) bits).
 * Because j < n/2, p is even and p = 2*rev_{lg-1}(j).  The pair of
 * bit-reversed slots (p, p+1) receives x[j] and x[j+n/2], and the first
 * butterfly stage has twiddle 1, hence
 *      y[p]   = x[j] + x[j+n/2]
 *      y[p+1] = x[j] - x[j+n/2]
 *
 * r8  = p*16                 (byte offset into y)
 * r10 = n*8                  = (n/2)*16 : byte offset of x[j+n/2]
 *                            = 32*(n/4) : top bit of the reversed counter
 *                                         in the same scaled units
 */
        lea     (,%rdi,8), %r10
        xor     %r8d, %r8d
        mov     %rdi, %rax
        shr     $1, %rax                /* loop count = n/2 */
.Lbr:
        vmovupd (%rdx), %xmm0           /* a = x[j]       */
        vmovupd (%rdx,%r10), %xmm1      /* b = x[j+n/2]   */
        vaddpd  %xmm1, %xmm0, %xmm2
        vsubpd  %xmm1, %xmm0, %xmm3
        vmovupd %xmm2, (%rcx,%r8)
        vmovupd %xmm3, 16(%rcx,%r8)
        add     $16, %rdx
        /* increment the reversed counter (scaled by 32) */
        mov     %r10, %r11
.Lbr1:
        test    %r11, %r8
        jz      .Lbr2
        xor     %r11, %r8
        shr     $1, %r11
        jmp     .Lbr1
.Lbr2:
        or      %r11, %r8
        dec     %rax
        jnz     .Lbr

/*
 * Remaining stages: len = 4, 8, ..., n
 *
 * rbx = half*16      (byte size of half a block)
 * r12 = len*16       (byte size of a block)
 * r9  = step*16      (= 16*n/len, twiddle stride in bytes)
 * r13 = y + n*16     (end of the array)
 */
        lea     (%r10,%r10), %r13
        add     %rcx, %r13                      /* y + n*16        */
        lea     (,%rdi,4), %r9                  /* (n/4)*16 bytes  */
        mov     $32, %rbx                       /* half = 2        */
        mov     $64, %r12                       /* len  = 4        */

.Lstage:
        mov     %rcx, %rax                      /* block base ptr  */
.Lblock:
        mov     %rax, %r10                      /* A pointer       */
        mov     %rsi, %r11                      /* twiddle pointer */
        lea     (%rax,%rbx), %r14               /* end of A range  */
.Lk:
        /* W = { tw[k*step], tw[(k+1)*step] } */
        vmovupd (%r11), %xmm4
        vinsertf128 $1, (%r11,%r9), %ymm4, %ymm4
        vmovddup %ymm4, %ymm5                   /* [wr0,wr0,wr1,wr1] */
        vshufpd $0x0F, %ymm4, %ymm4, %ymm6      /* [wi0,wi0,wi1,wi1] */

        vmovupd (%r10,%rbx), %ymm1              /* B = [br0,bi0,br1,bi1] */
        vshufpd $0x05, %ymm1, %ymm1, %ymm2      /*     [bi0,br0,bi1,br1] */
        vmulpd  %ymm5, %ymm1, %ymm1             /* wr*B                  */
        vmulpd  %ymm6, %ymm2, %ymm2             /* wi*swap(B)            */
        vaddsubpd %ymm2, %ymm1, %ymm1           /* B*W (complex)         */

        vmovupd (%r10), %ymm0                   /* A */
        vsubpd  %ymm1, %ymm0, %ymm3             /* A - B*W */
        vaddpd  %ymm1, %ymm0, %ymm0             /* A + B*W */
        vmovupd %ymm0, (%r10)
        vmovupd %ymm3, (%r10,%rbx)

        add     $32, %r10                       /* k += 2             */
        lea     (%r11,%r9,2), %r11              /* tw += 2*step       */
        cmp     %r14, %r10
        jb      .Lk

        add     %r12, %rax                      /* next block         */
        cmp     %r13, %rax
        jb      .Lblock

        add     %rbx, %rbx                      /* half *= 2          */
        add     %r12, %r12                      /* len  *= 2          */
        shr     $1, %r9                         /* step /= 2          */
        cmp     $16, %r9                        /* while (len <= n)   */
        jae     .Lstage

        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
