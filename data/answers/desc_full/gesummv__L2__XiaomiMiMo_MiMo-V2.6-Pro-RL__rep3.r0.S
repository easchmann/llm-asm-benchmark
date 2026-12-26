/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y);
 *
 *   y = alpha * A * x + beta * B * x
 *
 *   A, B : n x n matrices, row-major (element (i,j) at i*n + j)
 *   tmp, x, y : vectors of length n   (tmp is scratch only)
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
 *   rcx = tmp, r8 = x, r9 = y
 *
 * Only SSE2/AVX/AVX2 are used, no calls, no AVX-512.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        push    r12

        mov     r10, rdi              /* r10 = n (kept for the whole call) */
        mov     r12, rdi              /* r12 = rows still to do            */
        vmovapd xmm8, xmm0            /* xmm8 = alpha */
        vmovapd xmm9, xmm1            /* xmm9 = beta  */

        /* rsi = current A row
         * rdx = current B row
         * rcx = current tmp element
         * r9  = current y element
         * r8  = x (base)
         * rax = byte offset k inside the current row
         */

.Lrow:
        vpxor   ymm10, ymm10, ymm10   /* A accumulator, chunk 0 */
        vpxor   ymm11, ymm11, ymm11   /* A accumulator, chunk 1 */
        vpxor   ymm12, ymm12, ymm12   /* B accumulator, chunk 0 */
        vpxor   ymm13, ymm13, ymm13   /* B accumulator, chunk 1 */
        vpxor   ymm14, ymm14, ymm14   /* A scalar tail          */
        vpxor   ymm15, ymm15, ymm15   /* B scalar tail          */

        xor     eax, eax              /* k = 0 */
        mov     rdi, r10
        shr     rdi, 2                /* c4 = n/4  four-element chunks */
        test    rdi, rdi
        jz      .Ltail                /* n < 4 : scalar only */

        mov     r11, rdi
        shr     r11, 1                /* number of 8-element blocks */
        test    r11, r11
        jz      .Lchunk4

        .p2align 4
.Lv8:
        /* j = k/8 .. :  x[k..k+3] */
        vmovupd ymm0, [r8+rax]
        vmovupd ymm1, [rsi+rax]       /* A row */
        vmulpd  ymm1, ymm1, ymm0
        vaddpd  ymm10, ymm10, ymm1
        vmovupd ymm2, [rdx+rax]       /* B row */
        vmulpd  ymm2, ymm2, ymm0
        vaddpd  ymm12, ymm12, ymm2

        /* x[k+4..k+7] */
        vmovupd ymm3, [r8+rax+32]
        vmovupd ymm4, [rsi+rax+32]
        vmulpd  ymm4, ymm4, ymm3
        vaddpd  ymm11, ymm11, ymm4
        vmovupd ymm5, [rdx+rax+32]
        vmulpd  ymm5, ymm5, ymm3
        vaddpd  ymm13, ymm13, ymm5

        add     rax, 64
        dec     r11
        jnz     .Lv8

.Lchunk4:
        test    rdi, 1                /* one odd 4-chunk left? */
        jz      .Ltail
        vmovupd ymm0, [r8+rax]
        vmovupd ymm1, [rsi+rax]
        vmulpd  ymm1, ymm1, ymm0
        vaddpd  ymm10, ymm10, ymm1
        vmovupd ymm2, [rdx+rax]
        vmulpd  ymm2, ymm2, ymm0
        vaddpd  ymm12, ymm12, ymm2
        add     rax, 32

        /* up to 3 trailing elements */
.Ltail:
        mov     r11, r10
        and     r11, 3
        jz      .Lreduce
.Ls:
        vmovsd  xmm0, [rsi+rax]
        vmulsd  xmm0, xmm0, [r8+rax]
        vaddsd  xmm14, xmm14, xmm0
        vmovsd  xmm1, [rdx+rax]
        vmulsd  xmm1, xmm1, [r8+rax]
        vaddsd  xmm15, xmm15, xmm1
        add     rax, 8
        dec     r11
        jnz     .Ls

        /* horizontal reduction of the vector accumulators */
.Lreduce:
        vaddpd      ymm10, ymm10, ymm11
        vextractf128 xmm11, ymm10, 1
        vaddpd      xmm10, xmm10, xmm11
        vpermilpd   xmm11, xmm10, 1
        vaddsd      xmm10, xmm10, xmm11
        vaddsd      xmm10, xmm10, xmm14      /* sA = A row · x */

        vaddpd      ymm12, ymm12, ymm13
        vextractf128 xmm13, ymm12, 1
        vaddpd      xmm12, xmm12, xmm13
        vpermilpd   xmm13, xmm12, 1
        vaddsd      xmm12, xmm12, xmm13
        vaddsd      xmm12, xmm12, xmm15      /* sB = B row · x */

        vmovsd  [rcx], xmm10                  /* tmp[i] = sA (scratch) */
        vmulsd  xmm0, xmm8, xmm10             /* alpha * sA */
        vmulsd  xmm1, xmm9, xmm12             /* beta  * sB */
        vaddsd  xmm0, xmm0, xmm1              /* y[i] */
        vmovsd  [r9], xmm0

        /* next row */
        lea     rsi, [rsi+r10*8]
        lea     rdx, [rdx+r10*8]
        add     rcx, 8
        add     r9, 8
        dec     r12
        jnz     .Lrow

        pop     r12
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
