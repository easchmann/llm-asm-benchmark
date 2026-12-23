/*  fft.S -- GNU assembler, AT&T syntax, x86-64 System V (AVX, 128-bit VEX only)

    void fft(long n, const double *tw, const double *x, double *y)

    Computes  y[k] = sum_{j=0}^{n-1} x[j] * w((j*k) mod n),
    where w(m) = tw[m] for m < n/2 and w(m) = -tw[m - n/2] otherwise
    (i.e. tw[m] = w^m for a primitive n-th root w).  This is exactly the
    DFT with root of unity w = tw[1], evaluated as an iterative radix-2
    decimation-in-time Cooley-Tukey FFT:

      1) copy x[j] -> y[bitrev(j)],
      2) for len = 2,4,...,n do butterflies on every block of 2*len
         complexes; the twiddle for sub-index t is taken from
         tw[t * (n/len)] (t < len/2, so the index is always < n/2 and
         can be used directly); the "u - v*w" branch realizes w(idx+n/2).
    The identity w(m + n/2) = -w(m) makes this agree with the defined w.

    Only no-ymm-state VEX (xmm) instructions are used, no AVX-512,
    no calls, and y is never read before it is written.               */

    .text
    .globl  fft
    .type   fft, @function
    .p2align 5
fft:
    /* args: n=%rdi, tw=%rsi, x=%rdx, y=%rcx */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              /* %r12 = n (number of complexes)     */
    mov     %rdx, %rbx              /* %rbx = x base                      */
    mov     %rsi, %r14              /* %r14 = tw base                     */
    mov     %rcx, %r13              /* %r13 = y base                      */
    mov     %r12, %r15
    shl     $4, %r15                /* %r15 = 16*n = byte size of y and x */

    /* ------------- copy x[i] -> y[bitrev(i)] ------------- */
    xor     %r10d, %r10d            /* %r10 = 16*i   (byte offset in x)   */
    xor     %r9d,  %r9d             /* %r9  = 16*rev (byte offset in y)   */
    mov     %r15, %r11              /* end marker                         */
.Lbr_copy:
    vmovupd (%rbx,%r10,1), %xmm0
    vmovupd %xmm0, (%r13,%r9,1)
    add     $16, %r10
    cmp     %r11, %r10
    jae     .Lbr_done               /* all n elements copied              */
    /* advance rev in mirrored order; m = n/2 elements = 8*n bytes */
    mov     %r12, %rcx
    shl     $3, %rcx
.Lbr_scan:
    test    %rcx, %r9
    jz      .Lbr_or
    xor     %rcx, %r9               /* rev ^= m  (bytes: both <<4 units)  */
    shr     $1, %rcx                /* m /= 2                             */
    jmp     .Lbr_scan
.Lbr_or:
    or      %rcx, %r9               /* rev |= m                           */
    jmp     .Lbr_copy
.Lbr_done:

    /* ------------- butterfly stages: len = 2,4,...,n ------------- */
    mov     $16, %r9d               /* %r9  = 16*(len/2): u<->v distance  */
    mov     $32, %edx               /* %rdx = 16*len: block size (bytes)  */
    mov     %r15, %r10
    shr     $1, %r10                /* %r10 = 16*(n/len) twiddle byte step*/

.Lstage:
    cmp     %r15, %rdx
    ja      .Lfft_done              /* len > n  -> finished               */
    xor     %ecx, %ecx              /* %rcx = block start offset (bytes)  */
.Lblocks:
    lea     (%r13,%rcx,1), %rdi     /* %rdi = &y[i]           (u pointer) */
    lea     (%rdi,%r9,1), %rax      /* %rax = end of u section            */
    lea     (%rdi,%r9,1), %rsi      /* %rsi = &y[i+len/2]     (v pointer) */
    mov     %r14, %r8               /* %r8  = twiddle pointer (t=0)       */

.Ltloop:
    cmp     %rax, %rdi
    jae     .Lnextblock
    mov     %rax, %r11
    sub     %rdi, %r11              /* bytes remaining in this block      */
    cmp     $32, %r11
    jb      .Lone

    /* ---- pair of butterflies (t, t+1) ----
       u -> y[i+t], v -> y[i+t+len/2], w -> tw[t*step];
       computes v*w = (vre*wre - vim*wim) + i*(vre*wim + vim*wre),
       then y[i+t] = u+v*w and y[i+t+len/2] = u-v*w.                 */
    vmovupd (%rdi), %xmm0           /* u  = (ure,uim)                     */
    vmovupd (%rsi), %xmm1           /* v  = (vre,vim)                     */
    vmovupd (%r8),  %xmm2           /* w  = (wre,wim)                     */
    vshufpd $0, %xmm1, %xmm1, %xmm3 /* (vre,vre)                          */
    vshufpd $3, %xmm1, %xmm1, %xmm4 /* (vim,vim)                          */
    vmulpd  %xmm3, %xmm2, %xmm3     /* p = (vre*wre, vre*wim)             */
    vmulpd  %xmm4, %xmm2, %xmm4     /* q = (vim*wre, vim*wim)             */
    vshufpd $1, %xmm4, %xmm4, %xmm4 /* q = (vim*wim, vim*wre)             */
    vaddsubpd %xmm4, %xmm3, %xmm1   /* v*w = (p0-q1, p1+q0)               */
    vaddpd  %xmm1, %xmm0, %xmm5     /* u + v*w                            */
    vsubpd  %xmm1, %xmm0, %xmm4     /* u - v*w                            */
    vmovupd %xmm5, (%rdi)
    vmovupd %xmm4, (%rsi)

    vmovupd 16(%rdi), %xmm6         /* second butterfly (t+1)             */
    vmovupd 16(%rsi), %xmm7
    vmovupd (%r8,%r10,1), %xmm8
    vshufpd $0, %xmm7, %xmm7, %xmm9
    vshufpd $3, %xmm7, %xmm7, %xmm10
    vmulpd  %xmm9, %xmm8, %xmm9
    vmulpd  %xmm10, %xmm8, %xmm10
    vshufpd $1, %xmm10, %xmm10, %xmm10
    vaddsubpd %xmm10, %xmm9, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm11
    vsubpd  %xmm7, %xmm6, %xmm10
    vmovupd %xmm11, 16(%rdi)
    vmovupd %xmm10, 16(%rsi)

    add     $32, %rdi
    add     $32, %rsi
    lea     (%r8,%r10,2), %r8
    jmp     .Ltloop

.Lone:                          /* one leftover butterfly (when n/2 & 1)  */
    vmovupd (%rdi), %xmm0
    vmovupd (%rsi), %xmm1
    vmovupd (%r8),  %xmm2
    vshufpd $0, %xmm1, %xmm1, %xmm3
    vshufpd $3, %xmm1, %xmm1, %xmm4
    vmulpd  %xmm3, %xmm2, %xmm3
    vmulpd  %xmm4, %xmm2, %xmm4
    vshufpd $1, %xmm4, %xmm4, %xmm4
    vaddsubpd %xmm4, %xmm3, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm5
    vsubpd  %xmm1, %xmm0, %xmm4
    vmovupd %xmm5, (%rdi)
    vmovupd %xmm4, (%rsi)
    add     $16, %rdi
    add     $16, %rsi
    add     %r10, %r8
    jmp     .Ltloop

.Lnextblock:
    add     %rdx, %rcx              /* next block                         */
    cmp     %r15, %rcx
    jb      .Lblocks
    shl     $1, %r9                 /* len <<= 1, half <<= 1              */
    shl     $1, %rdx
    shr     $1, %r10                /* step = n/len halves                */
    jmp     .Lstage

.Lfft_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
