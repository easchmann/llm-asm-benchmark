/*
 * fft - iterative radix-2 DIT Cooley-Tukey FFT.
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 * System V AMD64 args: rdi = n, rsi = tw, rdx = x, rcx = y.
 *
 * Computes y_k = sum_j x_j * omega^(j*k), omega = exp(-2*pi*i/n).
 *
 * Algorithm:
 *   1) bit-reversal-permuted copy of x into y,
 *   2) doubling stages m = 2,4,...,n. The butterfly at (stage m, block k,
 *      offset j) needs w = exp(-2*pi*i*j/m) = tw[j*(n/m)]:
 *          t = w * y[k+j+m/2];  y[k+j] = u+t;  y[k+j+m/2] = u-t.
 *      Stage m=2 uses w = 1 (pure add/sub). For m>=4 two consecutive
 *      butterflies are done with 256-bit AVX ops: their data (y[k+j],
 *      y[k+j+1] and y[k+j+m/2], ...) are contiguous, and their twiddles
 *      tw[j*s], tw[(j+1)*s] (s = n/m) are loaded as one YMM pair.
 *
 * Complex multiply t = w*b is built as (per 128-bit lane):
 *      A = w * (br,br)         = (wr*br, wi*br)
 *      B = w * (bi,bi)         = (wr*bi, wi*bi)
 *      B swapped in-lane       = (wi*bi, wr*bi)
 *      t = addsub(B',A)        = (wr*br - wi*bi , wi*br + wr*bi)
 * Note: VPERMILPD with YMM can only broadcast one element per lane
 * (one imm bit per 128-bit lane), so the in-lane swap of B is done
 * with VPERMILPS, which has two imm bits per lane.
 */

    .text
    .globl  fft
    .type   fft, @function
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---------- 1) bit-reversal copy: y[rev(j)] = x[j] ---------- */
    mov     %rdi, %r15
    shl     $4, %r15                /* end byte offset = 16*n                  */
    xor     %r10d, %r10d            /* byte offset of x = 16*j                 */
    xor     %r11d, %r11d            /* bit-reversed index rev (complex units)  */
.Lbr:
    mov     %r11, %rax
    shl     $4, %rax                /* byte offset 16*rev                      */
    movups  (%rdx,%r10), %xmm0      /* x[2j], x[2j+1]                          */
    movups  %xmm0, (%rcx,%rax)      /* y[2*rev], y[2*rev+1]                    */
    /* rev <- rev+1 in bit-reversed (binary counter cascading from MSB) */
    mov     %rdi, %rax
    shr     $1, %rax                /* sep = n/2                               */
.Lbr_carry:
    test    %rax, %r11
    jz      .Lbr_set
    xor     %rax, %r11              /* clear this bit                          */
    shr     $1, %rax
    jmp     .Lbr_carry
.Lbr_set:
    or      %rax, %r11
    add     $16, %r10
    cmp     %r15, %r10
    jb      .Lbr

    /* ---------- 2a) first stage, m = 2 (all twiddles are 1) ---------- */
    cmp     $2, %rdi
    jb      .Lstages
    mov     %rdi, %r13
    shl     $4, %r13                /* end = 16*n                              */
    xor     %r12d, %r12d            /* byte offset into y                      */
.Ls2:
    movups  (%rcx,%r12), %xmm0      /* u = y[k]                                */
    movups  16(%rcx,%r12), %xmm1    /* b = y[k+1]                              */
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm2            /* u + b                                   */
    subpd   %xmm1, %xmm0            /* u - b                                   */
    movups  %xmm2, (%rcx,%r12)
    movups  %xmm0, 16(%rcx,%r12)
    add     $32, %r12               /* k += 2 complexes                        */
    cmp     %r13, %r12
    jb      .Ls2

    /* ---------- 2b) remaining stages: m = 4, 8, ..., n ---------- */
.Lstages:
    mov     $4, %ebx                /* m                                       */
    mov     %rdi, %rbp
    shr     $2, %rbp                /* stride = n/m                            */
.Lstage:
    cmp     %rdi, %rbx
    ja      .Ldone
    mov     %rbp, %r15
    shl     $4, %r15                /* 16*stride bytes = w-pair byte offset    */
    mov     %rbx, %r10
    shr     $1, %r10                /* mend = m/2 butterflies per block        */
    xor     %r12d, %r12d            /* k = 0                                   */
.Lk:
    mov     %r12, %r8
    shl     $4, %r8
    add     %rcx, %r8               /* u ptr = y + 16*k                        */
    lea     (%r8,%rbx,8), %r9       /* b ptr = y + 16*(k + m/2)                */
    mov     %rsi, %r14              /* w ptr = tw                              */
    xor     %r13d, %r13d            /* j = 0                                   */
.Lj:
    vmovups (%r14), %xmm0           /* w_j   = tw[j*stride] = (wr,wi)          */
    vmovups (%r14,%r15), %xmm1      /* w_j+1 = tw[(j+1)*stride] = (wr,wi)      */
    vinsertf128 $1, %xmm1, %ymm0, %ymm0   /* w = (w_j | w_j+1) per lane        */
    vmovups (%r8), %ymm1            /* u = y[k+j], y[k+j+1]                    */
    vmovups (%r9), %ymm2            /* b = y[k+j+m/2], y[k+j+m/2+1]            */
    vpermilpd $0, %ymm2, %ymm3      /* (br,br) per complex (in-lane broadcast) */
    vpermilpd $3, %ymm2, %ymm4      /* (bi,bi) per complex (in-lane broadcast) */
    vmulpd  %ymm0, %ymm3, %ymm3     /* A = (wr*br, wi*br)                      */
    vmulpd  %ymm0, %ymm4, %ymm4     /* B = (wr*bi, wi*bi)                      */
    vpermilps $5, %ymm4, %ymm4      /* B' = (wi*bi, wr*bi)  (in-lane swap)     */
    vaddsubpd %ymm4, %ymm3, %ymm3   /* t = (A_re - B'_re, A_im + B'_im) = w*b  */
    vmovapd %ymm1, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1     /* u + t                                   */
    vsubpd  %ymm3, %ymm5, %ymm5     /* u - t                                   */
    vmovups %ymm1, (%r8)
    vmovups %ymm5, (%r9)
    add     $32, %r8                /* advance u pair                          */
    add     $32, %r9                /* advance b pair                          */
    lea     (%r14,%r15,2), %r14     /* w ptr += 32*stride bytes (j += 2)       */
    add     $2, %r13
    cmp     %r10, %r13
    jb      .Lj
    add     %rbx, %r12              /* k += m                                  */
    cmp     %r12, %rdi
    ja      .Lk
    add     %rbx, %rbx              /* m <<= 1                                 */
    shr     $1, %rbp                /* stride >>= 1                            */
    jmp     .Lstage
.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
