/* call-id: 284076 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative radix-2 Cooley-Tukey (decimation in time):
 *   1. copy x into y applying the bit-reversal permutation
 *   2. log2(n) in-place butterfly stages over y
 *
 * twiddle for stage with half = len/2 and index k is
 *   tw[k * (n/len)] = exp(-2*pi*i*k/len)
 *
 * registers during the stage loops:
 *   rcx = y            rsi = tw
 *   r11 = 16*n         (total byte size of y)
 *   r8  = hb  = 16*half      (byte size of a half block)
 *   r9  = tsb = 16*(n/len)   (byte stride between consecutive twiddles)
 *   r10 = byte offset of current block
 *   rdi = running pointer into y, rdx = running pointer into tw
 *   rax = byte offset inside the half block (loop counter)
 */

    .text
    .globl  fft
    .type   fft, @function
fft:
    cmp     $1, %rdi
    jne     .Lgen
    /* n == 1 : plain copy */
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    ret

.Lgen:
    mov     %rdi, %r11
    shl     $4, %r11                /* r11 = 16*n = byte size of y   */
    mov     %rdi, %rax
    add     %rax, %rax              /* rax = 2*n (loop bound, in "double" units) */

    /* ---------- bit reversed copy: y[rev(j)] = x[j] ---------- */
    xor     %r8d, %r8d              /* r8 = 2*j   */
    xor     %r9d, %r9d              /* r9 = 2*rev */
.Lbr:
    movupd  (%rdx,%r8,8), %xmm0     /* x + 16*j */
    movupd  %xmm0, (%rcx,%r9,8)     /* y + 16*rev */
    /* increment the reversed counter: bit = n (doubled), while(rev&bit){rev^=bit;bit>>=1;} rev^=bit */
    mov     %rdi, %r10
.Lbr_c:
    test    %r10, %r9
    jz      .Lbr_s
    xor     %r10, %r9
    shr     $1, %r10
    jmp     .Lbr_c
.Lbr_s:
    xor     %r10, %r9
    add     $2, %r8
    cmp     %rax, %r8
    jb      .Lbr

    /* ---------- butterfly stages ---------- */
    mov     $16, %r8                /* hb  = 16   (half = 1)      */
    mov     %r11, %r9
    shr     $1, %r9                 /* tsb = 8*n  (stride = n/2)  */

.Lstage:
    xor     %r10d, %r10d            /* block offset = 0 */
    cmp     $32, %r8
    jb      .Lstage1                /* hb == 16 -> first stage, twiddle is 1 */

    /* ---- general stage: two butterflies (256 bit) per iteration ---- */
.Lblk2:
    lea     (%rcx,%r10), %rdi       /* p = y + i            */
    mov     %rsi, %rdx              /* t = tw               */
    xor     %eax, %eax
.Lk2:
    vmovupd (%rdi), %ymm0           /* u0,u1                */
    vmovupd (%rdi,%r8), %ymm1       /* v0,v1                */
    vmovupd (%rdx), %xmm2           /* w0                   */
    vinsertf128 $1, (%rdx,%r9), %ymm2, %ymm2   /* w1 in high lane */
    vmovddup %ymm1, %ymm3           /* (vr,vr) per lane     */
    vunpckhpd %ymm1, %ymm1, %ymm4   /* (vi,vi) per lane     */
    vshufpd $5, %ymm2, %ymm2, %ymm5 /* (wi,wr) per lane     */
    vmulpd  %ymm2, %ymm3, %ymm3     /* (vr*wr, vr*wi)       */
    vmulpd  %ymm5, %ymm4, %ymm4     /* (vi*wi, vi*wr)       */
    vaddsubpd %ymm4, %ymm3, %ymm3   /* v*w                  */
    vaddpd  %ymm3, %ymm0, %ymm6
    vsubpd  %ymm3, %ymm0, %ymm7
    vmovupd %ymm6, (%rdi)
    vmovupd %ymm7, (%rdi,%r8)
    add     $32, %rdi
    lea     (%rdx,%r9,2), %rdx
    add     $32, %rax
    cmp     %r8, %rax
    jb      .Lk2
    lea     (%r10,%r8,2), %r10      /* i += len */
    cmp     %r11, %r10
    jb      .Lblk2
    jmp     .Lnext

    /* ---- first stage: half == 1, twiddle == 1 ---- */
.Lstage1:
    vmovupd (%rcx,%r10), %xmm0
    vmovupd 16(%rcx,%r10), %xmm1
    vaddpd  %xmm1, %xmm0, %xmm2
    vsubpd  %xmm1, %xmm0, %xmm3
    vmovupd %xmm2, (%rcx,%r10)
    vmovupd %xmm3, 16(%rcx,%r10)
    add     $32, %r10
    cmp     %r11, %r10
    jb      .Lstage1

.Lnext:
    shl     $1, %r8                 /* half *= 2   */
    shr     $1, %r9                 /* stride /= 2 */
    cmp     %r11, %r8
    jb      .Lstage

    vzeroupper
    ret
    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
