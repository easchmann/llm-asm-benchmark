/* fft.S
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative radix-2 decimation-in-time FFT.
 *   rdi = n, rsi = tw, rdx = x, rcx = y   (System V AMD64)
 *
 * x, y: n interleaved complex numbers (2*n doubles each).
 * tw: n/2 complex numbers, tw[m] = omega^m, omega = exp(-2*pi*i/n).
 *
 * Steps:
 *   1. Bit-reversal permutation copy from x into y.
 *   2. For len = 2, 4, ..., n, perform the butterfly passes.
 *      Twiddle for position j in a pass of length len is
 *      omega^(j * n/len) = tw[j * (n/len)].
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

    mov     %rdi, %r12              /* r12 = n  */
    mov     %rsi, %r13              /* r13 = tw */
    mov     %rdx, %r14              /* r14 = x  */
    mov     %rcx, %r15              /* r15 = y  */

    /* ymm15 = sign mask (-0.0, 0.0, -0.0, 0.0) for complex multiply */
    movabs  $0x8000000000000000, %rax
    vmovq   %rax, %xmm15
    vperm2f128 $0, %ymm15, %ymm15, %ymm15

    /* ---------------- bit reversal: y[bitrev(j)] = x[j] ---------------- */
    xor     %eax, %eax              /* j   = 0 */
    xor     %ebx, %ebx              /* rev = 0 */
    mov     %r12, %rbp
    shr     $1, %rbp                /* rbp = n >> 1 */
.Lbr_loop:
    mov     %rax, %rdx
    shl     $4, %rdx                /* 16*j   */
    vmovupd (%r14,%rdx), %xmm0
    mov     %rbx, %rdx
    shl     $4, %rdx                /* 16*rev */
    vmovupd %xmm0, (%r15,%rdx)
    /* bit-reversed increment of rev */
    mov     %rbp, %r8
.Lbr_inc:
    test    %r8, %rbx
    jz      .Lbr_inc_done
    xor     %r8, %rbx
    shr     $1, %r8
    jmp     .Lbr_inc
.Lbr_inc_done:
    xor     %r8, %rbx
    inc     %rax
    cmp     %r12, %rax
    jb      .Lbr_loop

    /* ---------------- butterfly stages ---------------- */
    mov     %r12, %r11
    shl     $4, %r11                /* r11 = 16*n (size of data in bytes) */
    mov     $2, %rcx                /* rcx = len */
    cmp     %r12, %rcx
    ja      .Ldone                  /* n == 1: nothing to do */

.Lstage:
    mov     %rcx, %rbx
    shr     $1, %rbx                /* rbx = half = len/2 */
    mov     %rbx, %r8
    shl     $4, %r8                 /* r8 = 16*half: distance between legs */
    mov     %r12, %rax
    xor     %edx, %edx
    div     %rcx                    /* rax = n/len */
    shl     $4, %rax
    mov     %rax, %r9               /* r9 = twiddle stride in bytes */
    xor     %r10, %r10              /* r10 = block byte offset */

.Lblock:
    lea     (%r15,%r10), %rdi       /* pa = y + block + j */
    lea     (%rdi,%r8), %rdx        /* pb = pa + half */
    mov     %r13, %rsi              /* twp = tw */
    cmp     $2, %rbx
    jb      .Lscalar                /* half == 1 (len == 2) */

    /* vector loop: two butterflies (j and j+1) per iteration */
    mov     %rbx, %rax
    shr     $1, %rax                /* half/2 iterations (half is even) */
.Lvloop:
    vmovupd (%rdi), %ymm2           /* a0, a1 */
    vmovupd (%rdx), %ymm3           /* b0, b1 */
    vmovupd (%rsi), %xmm0           /* w_j        */
    vinsertf128 $1, (%rsi,%r9), %ymm0, %ymm0   /* w_j, w_{j+1} */
    vshufpd $0,  %ymm3, %ymm3, %ymm4           /* (br, br) per lane */
    vshufpd $15, %ymm3, %ymm3, %ymm5           /* (bi, bi) per lane */
    vshufpd $5,  %ymm0, %ymm0, %ymm1           /* (wi, wr) per lane */
    vmulpd  %ymm0, %ymm4, %ymm4                /* (br*wr, br*wi) */
    vmulpd  %ymm1, %ymm5, %ymm5                /* (bi*wi, bi*wr) */
    vxorpd  %ymm15, %ymm5, %ymm5               /* (-bi*wi, bi*wr) */
    vaddpd  %ymm5, %ymm4, %ymm4                /* v = b*w */
    vaddpd  %ymm4, %ymm2, %ymm6                /* a + v */
    vsubpd  %ymm4, %ymm2, %ymm7                /* a - v */
    vmovupd %ymm6, (%rdi)
    vmovupd %ymm7, (%rdx)
    add     $32, %rdi
    add     $32, %rdx
    lea     (%rsi,%r9,2), %rsi                 /* advance 2 twiddle slots */
    dec     %rax
    jnz     .Lvloop
    jmp     .Lnext

    /* scalar loop (used when half == 1) */
.Lscalar:
    mov     %rbx, %rax
.Lsloop:
    vmovupd (%rdi), %xmm2
    vmovupd (%rdx), %xmm3
    vmovupd (%rsi), %xmm0
    vshufpd $0, %xmm3, %xmm3, %xmm4            /* (br, br) */
    vshufpd $3, %xmm3, %xmm3, %xmm5            /* (bi, bi) */
    vshufpd $1, %xmm0, %xmm0, %xmm1            /* (wi, wr) */
    vmulpd  %xmm0, %xmm4, %xmm4
    vmulpd  %xmm1, %xmm5, %xmm5
    vxorpd  %xmm15, %xmm5, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4                /* v = b*w */
    vaddpd  %xmm4, %xmm2, %xmm6
    vsubpd  %xmm4, %xmm2, %xmm7
    vmovupd %xmm6, (%rdi)
    vmovupd %xmm7, (%rdx)
    add     $16, %rdi
    add     $16, %rdx
    add     %r9, %rsi
    dec     %rax
    jnz     .Lsloop

.Lnext:
    mov     %rcx, %rax
    shl     $4, %rax                /* 16*len */
    add     %rax, %r10
    cmp     %r11, %r10
    jb      .Lblock

    add     %rcx, %rcx              /* len *= 2 */
    cmp     %r12, %rcx
    jbe     .Lstage

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
