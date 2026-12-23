/*
 * atax(m, n, A, x, y, tmp)
 *
 * System V AMD64 ABI:
 *   rdi = m   (rows)
 *   rsi = n   (cols)
 *   rdx = A   (m x n, row-major)
 *   rcx = x   (n doubles)
 *   r8  = y   (n doubles, output)
 *   r9  = tmp (m doubles, scratch)
 *
 * y is zeroed first, then for every row i:
 *   tmp[i] = sum_j A[i][j]*x[j]
 *   y[j]  += A[i][j]*tmp[i]
 *
 * Vector width: 4 doubles (AVX 256-bit).  r11 = n & ~3 is the column
 * where the vectorised part of each column loop ends; the remaining
 * n mod 4 columns are handled by scalar loops.
 *
 * Only caller-saved registers are used, so the stack is untouched and
 * nothing needs to be saved or restored.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        movq    %rsi, %r11
        andq    $-4, %r11              /* r11 = n & ~3 */

        /* ---------------------------------------------------------- */
        /* y[j] = 0.0 for j in [0, n)                                  */
        /* ---------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        xorl    %r10d, %r10d           /* j = 0 */
Ly_vec:
        cmpq    %r11, %r10
        jae     Ly_scalar
        vmovupd %ymm0, (%r8,%r10,8)
        addq    $4, %r10
        jmp     Ly_vec
Ly_scalar:
        cmpq    %rsi, %r10
        jae     Lrow
        vmovsd  %xmm0, (%r8,%r10,8)
        addq    $1, %r10
        jmp     Ly_scalar

        .p2align 4
        /* ---------------------------------------------------------- */
        /* Row loop: rdx = &A[i][0], r9 = &tmp[i]                      */
        /* ---------------------------------------------------------- */
Lrow:
        /* --- tmp[i] = sum_j A[i][j] * x[j] --- */
        vpxor   %ymm1, %ymm1, %ymm1    /* four partial sums */
        xorl    %r10d, %r10d
Ldot_vec:
        cmpq    %r11, %r10
        jae     Ldot_reduce
        vmovupd (%rdx,%r10,8), %ymm2   /* A[i][j..j+3] */
        vmovupd (%rcx,%r10,8), %ymm3   /* x[j..j+3]    */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $4, %r10
        jmp     Ldot_vec

Ldot_reduce:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1    /* xmm1[0] = vector sum */

Ldot_scalar:
        cmpq    %rsi, %r10
        jae     Ldot_store
        vmovsd  (%rdx,%r10,8), %xmm2
        vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $1, %r10
        jmp     Ldot_scalar

Ldot_store:
        vmovsd  %xmm1, (%r9)           /* tmp[i] = s */
        vbroadcastsd (%r9), %ymm4      /* s in all four lanes */

        /* --- y[j] += A[i][j] * s --- */
        xorl    %r10d, %r10d
Lyup_vec:
        cmpq    %r11, %r10
        jae     Lyup_scalar
        vmovupd (%rdx,%r10,8), %ymm2   /* A[i][j..j+3] */
        vmulpd  %ymm4, %ymm2, %ymm2    /* * s */
        vaddpd  (%r8,%r10,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%r10,8)
        addq    $4, %r10
        jmp     Lyup_vec

Lyup_scalar:
        cmpq    %rsi, %r10
        jae     Lnext
        vmovsd  (%rdx,%r10,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2    /* * s (scalar in xmm1) */
        vaddsd  (%r8,%r10,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%r10,8)
        addq    $1, %r10
        jmp     Lyup_scalar

Lnext:
        /* r10 == n here, so the row stride is 8*n = r10*8 */
        leaq    (%rdx,%r10,8), %rdx    /* A -> next row */
        addq    $8, %r9                /* tmp -> &tmp[i+1] */
        decq    %rdi
        jnz     Lrow

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
