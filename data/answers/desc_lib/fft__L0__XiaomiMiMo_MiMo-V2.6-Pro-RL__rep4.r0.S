/*
 * void fft(long n, const double *tw, const double *x, double *y);
 *
 * Iterative radix-2 DIT FFT with an explicit permutation loop.
 * x, y : n complex values (interleaved re/im doubles, 2n doubles each)
 * tw   : n/2 complex twiddle factors (same layout), unused when n == 1
 *
 * SysV AMD64: rdi = n, rsi = tw, rdx = x, rcx = y
 */

    .text
    .globl  fft
    .type   fft, @function
fft:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              /* r12 = n                    */
    mov     %rsi, %r15              /* r15 = tw                   */
    mov     %rdx, %r14              /* r14 = x                    */
    mov     %rcx, %r13              /* r13 = y                    */

    /* ---------- bit-reversed copy:  y[2*rev(i)] = x[2*i] ---------- */
    xor     %r8d, %r8d              /* i = 0                      */
    xor     %r9d, %r9d              /* r = 0 (bit-reversed i)     */
    mov     %r12, %r11
    shr     %r11                    /* topmask = n >> 1           */

.Lcopy:
    cmp     %r12, %r8
    jae     .Lcopy_done

    mov     %r8, %rax
    shl     $4, %rax                /* byte offset 16*i           */
    mov     %r9, %rdx
    shl     $4, %rdx                /* byte offset 16*r           */
    vmovupd (%r14, %rax), %xmm0
    vmovupd %xmm0, (%r13, %rdx)

    /* next r in bit-reversed order */
    mov     %r11, %r10              /* mask = n >> 1              */
.Lbrev:
    test    %r10, %r9
    jz      .Lbrev_done
    xor     %r10, %r9
    shr     %r10
    jmp     .Lbrev
.Lbrev_done:
    xor     %r10, %r9               /* r |= mask                  */
    inc     %r8
    jmp     .Lcopy
.Lcopy_done:

    /* ------------------------- butterfly stages ------------------ */
    cmp     $1, %r12
    jbe     .Lret                   /* n == 1: copy was everything */

    mov     $1, %rbx                /* half = len/2 = 1           */
    mov     %r12, %rbp
    shr     %rbp
    shl     $4, %rbp                /* step16 = 16 * (n/len)      */
    mov     %r12, %rdx
    shl     $4, %rdx                /* endoff = 16 * n            */

.Lstage:
    xor     %r8, %r8                /* byte offset of block start */

.Lblock:
    lea     (%r13, %r8), %r10       /* a = y + 16*s               */
    mov     %rbx, %rax
    shl     $4, %rax                /* 16*half                    */
    lea     (%r10, %rax), %r11      /* b = y + 16*(s+half)        */
    mov     %r15, %r9               /* twiddle pointer = tw       */
    mov     %rbx, %rcx              /* j loop count = half        */

.Lbutterfly:
    vmovupd (%r10), %xmm0           /* a = (ar, ai)               */
    vmovupd (%r11), %xmm1           /* b = (br, bi)               */
    vmovupd (%r9),  %xmm2           /* w = (wr, wi)               */

    vshufpd $1, %xmm1, %xmm1, %xmm4 /* (bi, br)                   */
    vmulpd  %xmm1, %xmm2, %xmm3     /* (wr*br, wi*bi)             */
    vmulpd  %xmm4, %xmm2, %xmm5     /* (wr*bi, wi*br)             */
    vhsubpd %xmm5, %xmm3, %xmm6     /* lane0 = tr                 */
    vhaddpd %xmm5, %xmm3, %xmm7     /* lane1 = ti                 */
    vshufpd $2, %xmm7, %xmm6, %xmm6 /* t = (tr, ti)               */
    vaddpd  %xmm6, %xmm0, %xmm1     /* a + t                      */
    vsubpd  %xmm6, %xmm0, %xmm0     /* a - t                      */
    vmovupd %xmm1, (%r10)
    vmovupd %xmm0, (%r11)

    add     $16, %r10               /* next a                     */
    add     $16, %r11               /* next b                     */
    add     %rbp, %r9               /* twiddle += 16*step         */
    dec     %rcx
    jnz     .Lbutterfly

    /* next s block */
    mov     %rbx, %rax
    shl     $5, %rax                /* 32*half = 16*len           */
    add     %rax, %r8
    cmp     %rdx, %r8
    jb      .Lblock

    /* next stage */
    mov     %rbx, %rax
    shl     %rax                    /* len = 2*half               */
    cmp     %r12, %rax
    jae     .Lret                   /* len == n: done             */
    shl     %rbx                    /* half *= 2                  */
    shr     %rbp                    /* step16 /= 2                */
    jmp     .Lstage

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
