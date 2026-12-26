/*
 *  void trmv(long n, const double *L, const double *x, double *y);
 *
 *  y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 *  L is row-major, only j <= i is meaningful.  All work is done with AVX
 *  (256-bit packed multiplies/adds) plus scalar SSE2-style scalar ops for
 *  the 0..3 element tail of every row.
 *
 *  System V AMD64 registers:  rdi = n, rsi = L, rdx = x, rcx = y.
 *  Only caller-saved registers are used; no stack, no calls.
 */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        xorl    %r8d, %r8d                 /* i = 0 */

.L_row:
        cmpq    %rdi, %r8
        jge     .L_done

        leaq    1(%r8), %r10               /* m    = i+1  (entries used in row) */
        movq    %r10, %r11
        andq    $-4, %r11                  /* vmax = m & ~3  (multiple of 4)   */
        leaq    -16(%r11), %rax            /* last j that may start a 16-block */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorl    %r9d, %r9d                 /* j = 0 */

        /* ---- 4 vectors (16 doubles) per iteration, 4 accumulators ---- */
        cmpq    %rax, %r9
        jg      .L_vec4

.L_vec16:
        vmovupd  (%rsi,%r9,8),   %ymm4
        vmovupd 32(%rsi,%r9,8),  %ymm5
        vmovupd 64(%rsi,%r9,8),  %ymm6
        vmovupd 96(%rsi,%r9,8),  %ymm7

        vmulpd   (%rdx,%r9,8),   %ymm4, %ymm4
        vmulpd  32(%rdx,%r9,8),  %ymm5, %ymm5
        vmulpd  64(%rdx,%r9,8),  %ymm6, %ymm6
        vmulpd  96(%rdx,%r9,8),  %ymm7, %ymm7

        vaddpd  %ymm0, %ymm4, %ymm0
        vaddpd  %ymm1, %ymm5, %ymm1
        vaddpd  %ymm2, %ymm6, %ymm2
        vaddpd  %ymm3, %ymm7, %ymm3

        addq    $16, %r9
        cmpq    %rax, %r9
        jle     .L_vec16

        /* ---- one vector (4 doubles) per iteration ---- */
.L_vec4:
        cmpq    %r11, %r9
        jge     .L_red

.L_vec4_loop:
        vmovupd (%rsi,%r9,8), %ymm4
        vmulpd  (%rdx,%r9,8), %ymm4, %ymm4
        vaddpd  %ymm0, %ymm4, %ymm0
        addq    $4, %r9
        cmpq    %r11, %r9
        jl      .L_vec4_loop

        /* ---- horizontal sum of the four accumulators ---- */
.L_red:
        vaddpd  %ymm0, %ymm1, %ymm0
        vaddpd  %ymm2, %ymm3, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0        /* xmm0[0] = 4-lane sum */

        /* ---- scalar tail over the remaining 0..3 entries ---- */
        cmpq    %r10, %r9
        jge     .L_store

.L_scal:
        vmovsd  (%rsi,%r9,8), %xmm4
        vmulsd  (%rdx,%r9,8), %xmm4, %xmm4
        vaddsd  %xmm0, %xmm4, %xmm0
        addq    $1, %r9
        cmpq    %r10, %r9
        jl      .L_scal

.L_store:
        vmovsd  %xmm0, (%rcx,%r8,8)        /* y[i] = sum */
        leaq    (%rsi,%rdi,8), %rsi        /* next row of L (8*n bytes) */
        incq    %r8
        jmp     .L_row

.L_done:
        vzeroupper
        ret

        .size   trmv, .-trmv
