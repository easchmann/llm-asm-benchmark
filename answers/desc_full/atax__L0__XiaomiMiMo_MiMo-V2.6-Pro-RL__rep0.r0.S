/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * Memory layout:
 *     A   : m x n matrix, row major  -> element (i,j) = A[i*n + j]
 *     x   : n elements
 *     y   : n elements   (output only)
 *     tmp : m elements   (scratch)
 *
 * Computes:
 *     for j:          y[j]   = 0.0
 *     for i:          tmp[i] = sum_j A[i*n+j] * x[j]
 *                     for j: y[j] += A[i*n+j] * tmp[i]
 *
 * System V AMD64 calling convention:
 *     rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Implementation notes:
 *   - 256-bit AVX vector code with 128/SSE2 sized scalar tails.
 *   - "vmovupd/vmovsd" (unaligned) loads/stores are used, so no
 *     assumptions about alignment are made.
 *   - Separate multiplicand and add instructions are kept (no FMA),
 *     so the arithmetic is the same mul->add as in the C source and
 *     the per-element accumulation order is preserved for the y update.
 *   - Only AVX / SSE2 instructions; no AVX-512; no function calls.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:

        /* ----------------------------------------------------------
         * 1) y[0 .. n-1] = 0.0
         * ---------------------------------------------------------- */
        mov     %rsi, %rax              /* rax = n                 */
        mov     %r8, %r10               /* r10 = &y[0]             */
        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = 0.0              */

        cmp     $16, %rax
        jb      .Lzero_4
.Lzero_16:
        vmovupd %ymm0,   0(%r10)
        vmovupd %ymm0,  32(%r10)
        vmovupd %ymm0,  64(%r10)
        vmovupd %ymm0,  96(%r10)
        add     $128, %r10
        sub     $16, %rax
        cmp     $16, %rax
        jae     .Lzero_16

.Lzero_4:
        cmp     $4, %rax
        jb      .Lzero_tail
.Lzero_4_loop:
        vmovupd %ymm0, (%r10)
        add     $32, %r10
        sub     $4, %rax
        cmp     $4, %rax
        jae     .Lzero_4_loop

.Lzero_tail:
        test    %rax, %rax
        jz      .Lrows
.Lzero_tail_loop:
        vmovsd  %xmm0, (%r10)           /* store 0.0               */
        add     $8, %r10
        dec     %rax
        jnz     .Lzero_tail_loop

        /* ----------------------------------------------------------
         * 2) loop over the rows of A
         *    rdi = rows left, rsi = n, rdx = &A[i*n],
         *    rcx = x, r8 = y, r9 = &tmp[i]
         * ---------------------------------------------------------- */
.Lrows:
        test    %rdi, %rdi
        jz      .Ldone

.Lrow:
        /* --------------------------------------------------------
         * 2a) tmp[i] = dot(A_row , x)
         * -------------------------------------------------------- */
        mov     %rdx, %r10              /* r10 = &A[i*n]           */
        mov     %rcx, %r11              /* r11 = &x[0]             */
        mov     %rsi, %rax              /* rax = n (elements left) */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5

        cmp     $16, %rax
        jb      .Ldot_8
.Ldot_16:
        vmovupd   0(%r10), %ymm2
        vmovupd   0(%r11), %ymm3
        vmulpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm0, %ymm0

        vmovupd  32(%r10), %ymm2
        vmovupd  32(%r11), %ymm3
        vmulpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm1, %ymm1

        vmovupd  64(%r10), %ymm2
        vmovupd  64(%r11), %ymm3
        vmulpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm4, %ymm4

        vmovupd  96(%r10), %ymm2
        vmovupd  96(%r11), %ymm3
        vmulpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm5, %ymm5

        add     $128, %r10
        add     $128, %r11
        sub     $16, %rax
        cmp     $16, %rax
        jae     .Ldot_16

.Ldot_8:
        cmp     $8, %rax
        jb      .Ldot_4
        vmovupd   0(%r10), %ymm2
        vmovupd   0(%r11), %ymm3
        vmulpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm0, %ymm0
        vmovupd  32(%r10), %ymm2
        vmovupd  32(%r11), %ymm3
        vmulpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm1, %ymm1
        add     $64, %r10
        add     $64, %r11
        sub     $8, %rax

.Ldot_4:
        cmp     $4, %rax
        jb      .Ldot_hsum
        vmovupd   0(%r10), %ymm2
        vmovupd   0(%r11), %ymm3
        vmulpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm0, %ymm0
        add     $32, %r10
        add     $32, %r11
        sub     $4, %rax

        /* horizontal sum of the four partial accumulators */
.Ldot_hsum:
        vaddpd    %ymm1, %ymm0, %ymm0
        vaddpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd    %xmm2, %xmm0, %xmm0      /* xmm0 = [a0+a2, a1+a3] */
        vmovhlps  %xmm0, %xmm0, %xmm2      /* xmm2 = [a1+a3, ...]   */
        vaddsd    %xmm2, %xmm0, %xmm0      /* xmm0 = total          */

        /* scalar tail (0..3 elements) */
        test    %rax, %rax
        jz      .Ldot_end
.Ldot_tail:
        vmovsd    (%r10), %xmm2
        vmulsd    (%r11), %xmm2, %xmm2
        vaddsd    %xmm2, %xmm0, %xmm0
        add       $8, %r10
        add       $8, %r11
        dec       %rax
        jnz       .Ldot_tail
.Ldot_end:
        vmovsd    %xmm0, (%r9)             /* tmp[i] = sum          */

        /* --------------------------------------------------------
         * 2b) y[0..n-1] += A[i*n + 0 .. n-1] * tmp[i]
         * -------------------------------------------------------- */
        vbroadcastsd (%r9), %ymm2          /* ymm2 = tmp[i] x 4     */
        mov     %rdx, %r10                 /* r10 = &A[i*n]         */
        mov     %r8, %r11                  /* r11 = &y[0]           */
        mov     %rsi, %rax                 /* rax = n               */

        cmp     $8, %rax
        jb      .Ly_4
.Ly_8:
        vmovupd   0(%r10), %ymm0
        vmovupd   0(%r11), %ymm1
        vmulpd    %ymm2, %ymm0, %ymm0
        vaddpd    %ymm0, %ymm1, %ymm1
        vmovupd   %ymm1,  0(%r11)

        vmovupd  32(%r10), %ymm0
        vmovupd  32(%r11), %ymm1
        vmulpd    %ymm2, %ymm0, %ymm0
        vaddpd    %ymm0, %ymm1, %ymm1
        vmovupd   %ymm1, 32(%r11)

        add     $64, %r10
        add     $64, %r11
        sub     $8, %rax
        cmp     $8, %rax
        jae     .Ly_8

.Ly_4:
        cmp     $4, %rax
        jb      .Ly_tail
        vmovupd   0(%r10), %ymm0
        vmovupd   0(%r11), %ymm1
        vmulpd    %ymm2, %ymm0, %ymm0
        vaddpd    %ymm0, %ymm1, %ymm1
        vmovupd   %ymm1, (%r11)
        add     $32, %r10
        add     $32, %r11
        sub     $4, %rax

.Ly_tail:
        test    %rax, %rax
        jz      .Ly_done
.Ly_tail_loop:
        vmovsd    (%r10), %xmm0
        vmulsd    %xmm2, %xmm0, %xmm0      /* xmm2 lane 0 = tmp[i]  */
        vaddsd    (%r11), %xmm0, %xmm0
        vmovsd    %xmm0, (%r11)
        add       $8, %r10
        add       $8, %r11
        dec       %rax
        jnz       .Ly_tail_loop
.Ly_done:

        /* --------------------------------------------------------
         * next row
         * -------------------------------------------------------- */
        add     $8, %r9                    /* &tmp[i+1]             */
        lea     (%rdx, %rsi, 8), %rdx      /* &A[(i+1)*n]           */
        dec     %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
