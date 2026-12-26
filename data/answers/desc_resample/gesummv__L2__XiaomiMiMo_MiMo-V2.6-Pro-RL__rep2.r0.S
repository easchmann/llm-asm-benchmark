/*
 * gesummv:  y = alpha * A * x + beta * B * x
 *
 * System V AMD64 ABI arguments:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = A (n x n, row major), rdx = B (n x n, row major)
 *   rcx = tmp (n), r8 = x (n), r9 = y (n)
 *
 * Register usage inside the loop:
 *   r10 = rows left, r11 = column index j, rax = n & ~3 (vector limit)
 *   xmm2/ymm2, xmm3/ymm3 = vector accumulators for A*x and B*x
 *   xmm4, xmm5            = scalar accumulators for the tail
 *   ymm7 = x chunk, ymm8 = A chunk, ymm9 = B chunk
 *
 * Only AVX (128/256-bit) instructions are used; no external calls,
 * no callee-saved registers are touched, no stack use.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        mov     %rdi, %r10              /* rows left = n */
        mov     %rdi, %rax
        and     $-4, %rax               /* vector limit = n & ~3 */
        test    %r10, %r10
        jz      .Ldone

.Lrow:
        /* ---- initialise accumulators for this row ---- */
        vxorpd  %xmm2, %xmm2, %xmm2     /* vector sumA  (whole ymm zeroed) */
        vxorpd  %xmm3, %xmm3, %xmm3     /* vector sumB                      */
        vxorpd  %xmm4, %xmm4, %xmm4     /* scalar sumA                      */
        vxorpd  %xmm5, %xmm5, %xmm5     /* scalar sumB                      */
        xor     %r11, %r11              /* j = 0 */

        /* ---- vector main loop: 4 doubles per iteration ---- */
        cmp     %rax, %r11
        jae     .Ltail
.Lvec:
        vmovupd (%r8,%r11,8),  %ymm7    /* x[j..j+3]              */
        vmovupd (%rsi,%r11,8), %ymm8    /* A[i][j..j+3]           */
        vmulpd  %ymm7, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2     /* sumA += A row * x      */
        vmovupd (%rdx,%r11,8), %ymm9    /* B[i][j..j+3]           */
        vmulpd  %ymm7, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm3, %ymm3     /* sumB += B row * x      */
        add     $4, %r11
        cmp     %rax, %r11
        jb      .Lvec

        /* ---- scalar tail for the remaining 1..3 elements ---- */
.Ltail:
        cmp     %rdi, %r11
        jae     .Lsum
.Lscalar:
        vmovsd  (%rsi,%r11,8), %xmm6
        vmulsd  (%r8,%r11,8),  %xmm6, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4     /* sumA += A[i][j]*x[j]   */
        vmovsd  (%rdx,%r11,8), %xmm7
        vmulsd  (%r8,%r11,8),  %xmm7, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5     /* sumB += B[i][j]*x[j]   */
        inc     %r11
        cmp     %rdi, %r11
        jb      .Lscalar

        /* ---- horizontal sum of the 4-lane accumulators ---- */
.Lsum:
        vextractf128 $1, %ymm2, %xmm6   /* xmm6 = [a2, a3]        */
        vaddpd  %xmm2, %xmm6, %xmm6     /* [a0+a2, a1+a3]         */
        vhaddpd %xmm6, %xmm6, %xmm6     /* total of the 4 lanes   */
        vaddsd  %xmm4, %xmm6, %xmm6     /* + scalar part -> (Ax)i */

        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm3, %xmm7, %xmm7
        vhaddpd %xmm7, %xmm7, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7     /* (Bx)i                  */

        /* ---- store tmp[i], form y[i] = alpha*tmp[i] + beta*(Bx)i ---- */
        vmovsd  %xmm6, (%rcx)           /* tmp[i] = (Ax)i          */
        vmulsd  %xmm0, %xmm6, %xmm6     /* alpha * (Ax)i           */
        vmulsd  %xmm1, %xmm7, %xmm7     /* beta  * (Bx)i           */
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%r9)            /* y[i]                    */

        /* ---- advance pointers / counters ---- */
        add     $8, %rcx
        add     $8, %r9
        lea     (%rsi,%rdi,8), %rsi     /* next row of A           */
        lea     (%rdx,%rdi,8), %rdx     /* next row of B           */
        dec     %r10
        jnz     .Lrow

.Ldone:
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
