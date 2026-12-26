/* call-id: 054149 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Register plan (callee-saved held across the whole body):
 *   rbp = n
 *   r15 = y
 *   r14 = tw
 *   rbx = len
 *   r13 = half
 *   r12 = tw byte stride per j (16*step)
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

    mov     %rdi, %rbp               /* n  */
    mov     %rsi, %r14               /* tw */
    mov     %rcx, %r15               /* y  */
    mov     %rdx, %r9                /* x  */

    /* ---------------- n == 1 ---------------- */
    cmp     $1, %rbp
    jne     .Lmulti
    movsd   (%r9), %xmm0
    movsd   8(%r9), %xmm1
    movsd   %xmm0, (%r15)
    movsd   %xmm1, 8(%r15)
    jmp     .Lepilogue

.Lmulti:
    /* =================================================================
     * Bit-reversal permutation copy: y[2*rev(i)] = x[2*i]
     *   r8  = i
     *   rdi = r          (reversed counter)
     *   r10 = n>>1       (top bit mask)
     *   r9  = x
     * ================================================================= */
    xor     %r8,  %r8
    xor     %rdi, %rdi
    mov     %rbp, %r10
    shr     $1,   %r10

.Lbr_loop:
    mov     %r8,  %rax
    shl     $4,   %rax
    mov     %rdi, %rcx
    shl     $4,   %rcx
    movupd  (%r9,%rax), %xmm0
    movupd  %xmm0, (%r15,%rcx)

    inc     %r8
    cmp     %rbp, %r8
    jae     .Lbr_done

    mov     %r10, %r11               /* bit = n>>1 */
.Lbr_carry:
    test    %r11, %rdi
    je      .Lbr_set
    xor     %r11, %rdi
    shr     $1,   %r11
    jmp     .Lbr_carry
.Lbr_set:
    xor     %r11, %rdi
    jmp     .Lbr_loop

.Lbr_done:

    /* =================================================================
     * Stage len = 2 (twiddle factor is exactly 1):
     *   y[s], y[s+1]  ->  y[s]+y[s+1], y[s]-y[s+1]
     * ================================================================= */
    mov     %r15, %rax
    mov     %rbp, %rcx               /* complex numbers left */
    cmp     $4,   %rbp
    jb      .Llen2_tail

.Llen2_vec:
    vmovupd (%rax),   %ymm0          /* a0r a0i b0r b0i */
    vmovupd 32(%rax), %ymm1          /* a1r a1i b1r b1i */
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm2   /* a0r a0i a1r a1i */
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm3   /* b0r b0i b1r b1i */
    vaddpd  %ymm3, %ymm2, %ymm4
    vsubpd  %ymm3, %ymm2, %ymm5
    vperm2f128 $0x20, %ymm5, %ymm4, %ymm6   /* sum0 diff0 */
    vperm2f128 $0x31, %ymm5, %ymm4, %ymm7   /* sum1 diff1 */
    vmovupd %ymm6, (%rax)
    vmovupd %ymm7, 32(%rax)
    add     $64,  %rax
    sub     $4,   %rcx
    jnz     .Llen2_vec
    jmp     .Llen2_done

.Llen2_tail:                         /* n == 2 */
    movupd  (%rax),   %xmm0
    movupd  16(%rax), %xmm1
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm0
    subpd   %xmm1, %xmm2
    movupd  %xmm0, (%rax)
    movupd  %xmm2, 16(%rax)

.Llen2_done:
    cmp     $2, %rbp
    je      .Lfinish

    /* =================================================================
     * Stages len = 4, 8, ..., n
     * ================================================================= */
    mov     $4, %rbx                 /* len */

.Louter_len:
    mov     %rbx, %r13
    shr     $1,   %r13               /* half = len/2 */

    /* step = n / len ; twiddle byte stride = 16 * step */
    mov     %rbp, %rax
    xor     %rdx, %rdx
    div     %rbx
    shl     $4,   %rax
    mov     %rax, %r12               /* r12 = 16*step */

    mov     %r13, %r10
    shl     $4,   %r10               /* r10 = 16*half (a->b byte offset) */

    mov     %rbp, %r9
    shl     $4,   %r9                /* r9 = 16*n  (end byte offset) */

    xor     %rcx, %rcx               /* rcx = block byte offset (s) */

.Lblock:
    lea     (%r15,%rcx), %rsi        /* a pointer */
    lea     (%rsi,%r10), %rdi        /* b pointer */
    mov     %r14, %r11               /* tw pointer */
    mov     %r13, %r8                /* j remaining */

    cmp     $2, %r8
    jb      .Lj_scalar

.Lj_vec:
    /* --- two butterflies (j, j+1) --- */
    vmovupd (%rdi), %ymm0                 /* b: b0r b0i b1r b1i */
    vmovupd (%rsi), %ymm1                 /* a: a0r a0i a1r a1i */

    vmovupd (%r11), %xmm2                 /* wr0 wi0 */
    vmovupd (%r11,%r12), %xmm3            /* wr1 wi1 */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2   /* wr0 wi0 wr1 wi1 */

    vunpcklpd %ymm2, %ymm2, %ymm4         /* wr0 wr0 wr1 wr1 */
    vunpckhpd %ymm2, %ymm2, %ymm5         /* wi0 wi0 wi1 wi1 */

    vshufpd $0x5, %ymm0, %ymm0, %ymm6     /* b0i b0r b1i b1r */

    vmulpd  %ymm4, %ymm0, %ymm7           /* wr*br , wr*bi */
    vmulpd  %ymm5, %ymm6, %ymm8           /* wi*bi , wi*br */
    /* addsubpd: element0 = sub, element1 = add (per 128-bit lane) */
    vaddsubpd %ymm8, %ymm7, %ymm9         /* tr , ti */

    vaddpd  %ymm9, %ymm1, %ymm10          /* a + t */
    vsubpd  %ymm9, %ymm1, %ymm11          /* a - t */
    vmovupd %ymm10, (%rsi)
    vmovupd %ymm11, (%rdi)

    add     $32, %rsi
    add     $32, %rdi
    lea     (%r11,%r12,2), %r11
    sub     $2,  %r8
    cmp     $2,  %r8
    jae     .Lj_vec
    test    %r8, %r8
    jz      .Lj_end

.Lj_scalar:
    movupd  (%rdi), %xmm0            /* br bi */
    movupd  (%rsi), %xmm1            /* ar ai */
    movupd  (%r11), %xmm2            /* wr wi */
    movapd  %xmm2, %xmm3
    unpcklpd %xmm3, %xmm3            /* wr wr */
    unpckhpd %xmm2, %xmm2            /* wi wi */
    movapd  %xmm0, %xmm6
    shufpd  $1, %xmm6, %xmm6         /* bi br */
    mulpd   %xmm3, %xmm0             /* wr*br  wr*bi */
    mulpd   %xmm2, %xmm6             /* wi*bi  wi*br */
    addsubpd %xmm6, %xmm0            /* tr ti */
    movapd  %xmm1, %xmm5
    addpd   %xmm0, %xmm1             /* a + t */
    subpd   %xmm0, %xmm5             /* a - t */
    movupd  %xmm1, (%rsi)
    movupd  %xmm5, (%rdi)

    add     $16, %rsi
    add     $16, %rdi
    add     %r12, %r11
    dec     %r8
    jnz     .Lj_scalar

.Lj_end:
    mov     %rbx, %rax
    shl     $4,   %rax               /* 16*len */
    add     %rax, %rcx               /* s += len */
    cmp     %r9,  %rcx
    jb      .Lblock

    shl     $1, %rbx                 /* len *= 2 */
    cmp     %rbp, %rbx
    jbe     .Louter_len

.Lfinish:
    vzeroupper

.Lepilogue:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
