/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L * x for the lower triangular part (incl. diagonal) of the
 * row-major n x n matrix L.  Entries with j > i are never read.
 * Row i:  y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * System V AMD64:  %rdi = n, %rsi = L, %rdx = x, %rcx = y
 *
 * Per row, the leading (i+1) valid elements are reduced with 4-wide
 * AVX multiplies: 16-element quad groups (4 accumulators for ILP),
 * then a leftover pair / single 4-element block, then 0..3 elements
 * scalar.  A horizontal reduction plus the scalar tail produce y[i].
 *
 * Only AVX (VEX) instructions; no FMA3, no AVX-512, no calls,
 * no callee-saved registers used, no stack usage.
 */

    .text
    .align  16
    .globl  trmv
    .type   trmv, @function
trmv:
.cfi_startproc
    mov     %rsi, %r8           /* r8  = &L[i*n] : row base, += 8n/row  */
    mov     %rdi, %rsi          /* rsi = rows still to process          */
    test    %rsi, %rsi
    je      9f                  /* n <= 0 : nothing to do (n >= 1 ok)   */

.Lrow_loop:
    dec     %rsi                /* rsi = n - i - 1                      */
    mov     %rdi, %rax
    sub     %rsi, %rax          /* rax = m = i + 1 (valid row length)   */

    mov     %r8,  %r9           /* r9  : scan pointer inside L row      */
    mov     %rdx, %r10          /* r10 : scan pointer inside x          */

    vxorpd  %ymm4, %ymm4, %ymm4 /* accumulator, lane block 0            */
    vxorpd  %ymm5, %ymm5, %ymm5 /* accumulator, lane block 1            */
    vxorpd  %ymm6, %ymm6, %ymm6 /* accumulator, lane block 2            */
    vxorpd  %ymm7, %ymm7, %ymm7 /* accumulator, lane block 3            */

    mov     %rax, %r11
    shr     $2,   %r11          /* r11 = q : number of full 4-blocks    */

    mov     %r11, %rax
    shr     $2,   %rax          /* rax = number of 16-element groups    */
    je      2f
1:  /* --- 4 blocks / 16 elements per iteration ----------------------- */
    vmovupd  0(%r9),  %ymm1
    vmulpd   0(%r10), %ymm1, %ymm1
    vaddpd   %ymm1, %ymm4, %ymm4
    vmovupd 32(%r9),  %ymm2
    vmulpd  32(%r10), %ymm2, %ymm2
    vaddpd   %ymm2, %ymm5, %ymm5
    vmovupd 64(%r9),  %ymm3
    vmulpd  64(%r10), %ymm3, %ymm3
    vaddpd   %ymm3, %ymm6, %ymm6
    vmovupd 96(%r9),  %ymm0
    vmulpd  96(%r10), %ymm0, %ymm0
    vaddpd   %ymm0, %ymm7, %ymm7
    add     $128, %r9
    add     $128, %r10
    dec     %rax
    jne     1b
2:
    /* --- 0..3 leftover full 4-element blocks ------------------------- */
    and     $3, %r11
    cmp     $2, %r11
    jb      3f                  /* 0 or 1 leftover : no pair            */
    vmovupd  0(%r9),  %ymm1
    vmulpd   0(%r10), %ymm1, %ymm1
    vaddpd   %ymm1, %ymm4, %ymm4
    vmovupd 32(%r9),  %ymm2
    vmulpd  32(%r10), %ymm2, %ymm2
    vaddpd   %ymm2, %ymm5, %ymm5
    add     $64, %r9
    add     $64, %r10
3:  test    $1, %r11
    je      4f                  /* even leftover : no single block      */
    vmovupd  0(%r9),  %ymm1
    vmulpd   0(%r10), %ymm1, %ymm1
    vaddpd   %ymm1, %ymm4, %ymm4
    add     $32, %r9
    add     $32, %r10
4:
    /* --- scalar tail: m & 3 elements --------------------------------- */
    vxorpd  %xmm3, %xmm3, %xmm3 /* scalar accumulator (0 when unused)   */
    mov     %rdi, %rax
    sub     %rsi, %rax          /* rax = m again                        */
    and     $3,   %rax
    je      6f
5:  vmovsd   0(%r9),  %xmm1
    vmulsd   0(%r10), %xmm1, %xmm1
    vaddsd   %xmm1, %xmm3, %xmm3
    add     $8, %r9
    add     $8, %r10
    dec     %rax
    jne     5b
6:
    /* --- horizontal reduction, add scalar tail, store ---------------- */
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm4, %xmm1, %xmm1 /* lanes: (A0+A2, A1+A3)                */
    vhaddpd %xmm1, %xmm1, %xmm1 /* lane0 = full sum                     */
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    add     $8, %rcx            /* next y element                       */

    lea     (%r8,%rdi,8), %r8   /* next row base: += n * 8              */
    test    %rsi, %rsi
    jne     .Lrow_loop
9:
    vzeroupper
    ret
.cfi_endproc
    .size   trmv, . - trmv

    .section .note.GNU-stack,"",@progbits
