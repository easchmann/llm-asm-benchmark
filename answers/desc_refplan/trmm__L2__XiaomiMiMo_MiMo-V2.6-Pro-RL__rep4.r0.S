/* trmm:  B <- alpha * A^T * B
 *   A : m x m, row-major, unit lower triangular (only A[k][i], k > i, are meaningful)
 *   B : m x n, row-major, overwritten with the result
 *
 * (A^T B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
 *
 * Registers:
 *   rdi = m, rsi = n, rdx = A, rcx = B, alpha broadcast in ymm0
 *   r9  = i                     rbx  = j
 *   r12 = n & -3 (vector limit) r11  = k
 *   r8  = &B[i][0]              r10  = &B[k][0]
 *   rax = &A[k][i]              ymm2 = broadcast A[k][i]
 *   ymm3, ymm4 = temporaries
 */
        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        /* broadcast alpha into ymm0 */
        subq    $8, %rsp
        vmovsd  %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm0
        addq    $8, %rsp

        movq    %rsi, %r12
        andq    $-4, %r12              /* r12 = n & ~3 */

        testq   %rdi, %rdi
        jle     .Ldone

        xorq    %r9, %r9               /* i = 0 */

.Louter:
        /* r8 = &B[i][0] = B + 8*n*i */
        movq    %r9, %r8
        imulq   %rsi, %r8
        leaq    (%rcx,%r8,8), %r8

        /* rax = &A[i+1][i] = A + 8*((i+1)*m + i) */
        movq    %r9, %rax
        imulq   %rdi, %rax
        addq    %r9, %rax
        addq    %rdi, %rax
        leaq    (%rdx,%rax,8), %rax

        /* k = i+1 */
        movq    %r9, %r11
        incq    %r11
        cmpq    %rdi, %r11
        jge     .Lscale                /* nothing to accumulate */

        /* r10 = &B[i+1][0] */
        leaq    (%r8,%rsi,8), %r10

.Lkloop:
        vbroadcastsd (%rax), %ymm2     /* ymm2 = A[k][i] */

        xorq    %rbx, %rbx             /* j = 0 */
.Lvloop:
        cmpq    %r12, %rbx
        jge     .Lsloop
        vmovupd (%r8,%rbx,8),  %ymm3   /* B[i][j..] */
        vmovupd (%r10,%rbx,8), %ymm4   /* B[k][j..] */
        vmulpd  %ymm4, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lvloop

.Lsloop:
        cmpq    %rsi, %rbx
        jge     .Lknext
        vmovsd  (%r8,%rbx,8),  %xmm3
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  %xmm4, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm4
        vmovsd  %xmm4, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lsloop

.Lknext:
        incq    %r11
        leaq    (%rax,%rdi,8), %rax    /* next row of the column, +8*m */
        leaq    (%r10,%rsi,8), %r10    /* next row of B, +8*n */
        cmpq    %rdi, %r11
        jl      .Lkloop

.Lscale:
        /* B[i] *= alpha */
        xorq    %rbx, %rbx
.Lsv:
        cmpq    %r12, %rbx
        jge     .Lss
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm3, %ymm0, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lsv

.Lss:
        cmpq    %rsi, %rbx
        jge     .Lnext
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm3, %xmm0, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lss

.Lnext:
        incq    %r9
        cmpq    %rdi, %r9
        jl      .Louter

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
