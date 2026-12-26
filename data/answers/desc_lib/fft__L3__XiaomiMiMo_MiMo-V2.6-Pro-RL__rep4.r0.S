/*  fft(n, tw, x, y)   --   x86-64, System V ABI, AVX/AVX2
 *
 *  void fft(long n, const double *tw, const double *x, double *y);
 *
 *  Iterative radix-2 Cooley-Tukey DFT (decimation in time):
 *
 *    1) bit-reversed copy of x into y  (y[i] = x[bitrev(i)])
 *    2) in place butterflies on y, for len = 2, 4, ..., n:
 *
 *         h      = len/2
 *         stride = n/len
 *         for base = 0 .. n-1 step len
 *             for j = 0 .. h-1
 *                 w = tw[j*stride]                       ( = W_len^j )
 *                 t = w * y[base+h+j]
 *                 y[base+j]   = y[base+j] + t
 *                 y[base+h+j] = y[base+j] - t
 *
 *  ymm layout used by the butterfly:  U = [u0r,u0i,u1r,u1i],
 *                                     V = [v0r,v0i,v1r,v1i],
 *                                     W = [w0r,w0i,w1r,w1i].
 *
 *  Complex product W*V is obtained from
 *      A = W  * V                  B = swapPairs(W) * V
 *      T = addsub( unpcklpd(A,B), unpckhpd(A,B) )
 *  which yields T = [w0*v0 , w1*v1] in interleaved memory order.
 */

    .section .note.GNU-stack,"",@progbits
    .text
    .p2align 4
    .globl  fft
    .type   fft, @function
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              /* n  */
    mov     %rsi, %r13              /* tw */
    mov     %rdx, %r14              /* x  */
    mov     %rcx, %r15              /* y  */

    /* ---------------------------------------------------------------
     * Bit-reversed copy:  y[i] = x[bitrev(i)].
     *   %rbx = j = bitrev(i)   %r8 = 2*i (double pair index in y)
     *   %rbp = n-1            %r9 = 2*n
     * ------------------------------------------------------------- */
    xor     %ebx, %ebx
    xor     %r8d, %r8d
    mov     %r12, %rbp
    dec     %rbp
    lea     (%r12,%r12), %r9

    .p2align 4
.Lcopy:
    lea     (%rbx,%rbx), %rax
    vmovupd (%r14,%rax,8), %xmm0        /* x[j]   (2 doubles) */
    vmovupd %xmm0, (%r15,%r8,8)         /* y[i]               */
    add     $2, %r8
    cmp     %r9, %r8
    je      .Lcopied

    /* next reversed counter:  j = (j & (m-1)) | m,
     * where m is the highest zero bit of j (inside log2(n) bits)  */
    mov     %rbx, %rax
    not     %rax
    and     %rbp, %rax                  /* zero bits of j        */
    bsr     %rax, %rcx                  /* index of highest zero */
    mov     $1, %rdx
    shl     %cl, %rdx                   /* m = 1 << index        */
    mov     %rdx, %rax
    dec     %rax
    and     %rbx, %rax
    or      %rdx, %rax
    mov     %rax, %rbx
    jmp     .Lcopy

.Lcopied:
    cmp     $2, %r12
    jb      .Ldone

    /* ---------------------------------------------------------------
     * First stage (len = 2): twiddle is 1, hence for each pair
     *   y[2k] = u + v ,  y[2k+1] = u - v .
     * ------------------------------------------------------------- */
    mov     %r12, %rcx
    shr     %rcx                        /* n/2 butterflies */
    mov     %r15, %rdi

    .p2align 4
.Ls1:
    vmovupd (%rdi), %ymm0                       /* [u, v]      */
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1       /* [v, u]      */
    vaddpd  %ymm1, %ymm0, %ymm2                 /* [u+v, u+v]  */
    vsubpd  %ymm1, %ymm0, %ymm3                 /* [u-v, v-u]  */
    vperm2f128 $0x20, %ymm3, %ymm2, %ymm0       /* [u+v, u-v]  */
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jnz     .Ls1

    /* ---------------------------------------------------------------
     * Remaining stages: len = 4, 8, ..., n.
     *   %r10 = n/len   (number of blocks, == twiddle stride)
     *   %r8  = len/4   (number of two-butterfly steps per block)
     * ------------------------------------------------------------- */
    mov     %r12, %r10
    shr     $2, %r10
    test    %r10, %r10
    jz      .Ldone
    mov     $1, %r8d

    .p2align 4
.Lstage:
    cmp     $1, %r10
    je      .Lfinal

    mov     %r8, %r11
    shl     $5, %r11                /* voff = 16*h bytes = 32*(h/2)  */
    mov     %r10, %r9
    shl     $4, %r9                 /* woff = 16*stride bytes        */
    mov     %r10, %rbx              /* number of blocks              */
    mov     %r15, %rdi              /* u pointer                     */

    .p2align 4
.Lblock:
    lea     (%rdi,%r11), %rsi       /* v pointer = u + 16*h          */
    mov     %r13, %rdx              /* twiddle j     pointer         */
    lea     (%rdx,%r9), %rcx        /* twiddle j+1   pointer         */
    mov     %r8, %rax

    .p2align 4
.Lbfly:
    vmovupd (%rdi), %ymm0                        /* U = [u0, u1]     */
    vmovupd (%rsi), %ymm1                        /* V = [v0, v1]     */
    vmovupd (%rdx), %xmm2                        /* [w0.r, w0.i]     */
    vinsertf128 $1, (%rcx), %ymm2, %ymm2         /* W = [w0, w1]     */
    vmulpd  %ymm1, %ymm2, %ymm3                  /* A = W * V        */
    vpermilpd $5, %ymm2, %ymm4                   /* W with pairs swapped */
    vmulpd  %ymm1, %ymm4, %ymm5                  /* B = swappedW * V */
    vunpcklpd %ymm5, %ymm3, %ymm6                /* X                */
    vunpckhpd %ymm5, %ymm3, %ymm7                /* Y                */
    vaddsubpd %ymm7, %ymm6, %ymm8                /* T = W * V        */
    vaddpd  %ymm8, %ymm0, %ymm9                  /* U + T            */
    vsubpd  %ymm8, %ymm0, %ymm10                 /* U - T            */
    vmovupd %ymm9, (%rdi)
    vmovupd %ymm10, (%rsi)
    add     $32, %rdi
    add     $32, %rsi
    lea     (%rdx,%r9,2), %rdx                    /* wptr  += 2*woff */
    lea     (%rcx,%r9,2), %rcx                    /* wptr2 += 2*woff */
    dec     %rax
    jnz     .Lbfly

    lea     (%rdi,%r11), %rdi                     /* next block      */
    dec     %rbx
    jnz     .Lblock
    jmp     .Lnext

    /* ---------------------------------------------------------------
     * Last stage (stride == 1): consecutive twiddles are contiguous,
     * so one 256-bit load fetches both of them.
     * ------------------------------------------------------------- */
    .p2align 4
.Lfinal:
    mov     %r8, %r11
    shl     $5, %r11
    mov     %r15, %rdi
    lea     (%rdi,%r11), %rsi
    mov     %r13, %rdx
    mov     %r8, %rax

    .p2align 4
.Lbfly2:
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2                         /* W = [w0, w1] */
    vmulpd  %ymm1, %ymm2, %ymm3
    vpermilpd $5, %ymm2, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm5
    vunpcklpd %ymm5, %ymm3, %ymm6
    vunpckhpd %ymm5, %ymm3, %ymm7
    vaddsubpd %ymm7, %ymm6, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm9
    vsubpd  %ymm8, %ymm0, %ymm10
    vmovupd %ymm9, (%rdi)
    vmovupd %ymm10, (%rsi)
    add     $32, %rdi
    add     $32, %rsi
    add     $32, %rdx
    dec     %rax
    jnz     .Lbfly2

.Lnext:
    add     %r8, %r8              /* h/2   *= 2                       */
    shr     %r10                  /* n/len /= 2                       */
    jnz     .Lstage

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   fft, .-fft
