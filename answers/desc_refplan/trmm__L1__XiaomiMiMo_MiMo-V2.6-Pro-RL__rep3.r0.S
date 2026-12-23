/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A : m x m, row-major, unit lower triangular (only A[k][i] with k > i used).
 * B : m x n, row-major, overwritten in place with
 *      B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Rows of B are processed with increasing i; row i only reads rows k > i,
 * which are still untouched, so the update is done in place.
 *
 * SysV: m=rdi, n=rsi, alpha=xmm0, A=rdx, B=rcx.
 *   r9   = i                       r8  = &B[i][0]
 *   r11  = remaining k iterations  r10 = &B[k][0]
 *   rax  = &A[k][i]                rdx = A (base)
 *   rbx  = j                       r12 = n & ~3
 *   rcx  = i*m + i (element offset of A[i][i])
 *   ymm0 = alpha broadcast, ymm2 = A[k][i] broadcast
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd %xmm0, %ymm0           /* ymm0 = alpha (every lane) */

        movq    %rsi, %r12
        andq    $-4, %r12                   /* r12 = n & ~3 */

        movq    %rcx, %r8                   /* r8  = &B[0][0]               */
        xorl    %ecx, %ecx                  /* rcx = i*m + i (A[i][i] off)  */
        xorl    %r9d, %r9d                  /* r9  = i                      */

        .p2align 4
.L_row:
        cmpq    %rdi, %r9
        jge     .L_done

        movq    %rdi, %r11
        subq    %r9, %r11
        decq    %r11                        /* r11 = m - i - 1              */
        jle     .L_scale                    /* nothing below the diagonal   */

        leaq    (%rdx,%rcx,8), %rax         /* rax = &A[i][i]               */
        leaq    (%rax,%rdi,8), %rax         /* rax = &A[i+1][i]             */
        leaq    (%r8,%rsi,8), %r10          /* r10 = &B[i+1][0]             */

        .p2align 4
.L_k:
        vbroadcastsd (%rax), %ymm2          /* ymm2 = A[k][i]               */

        xorl    %ebx, %ebx                  /* j = 0                        */
        cmpq    %r12, %rbx
        jae     .L_k_scalar

        .p2align 4
.L_k_vec:
        vmovupd (%r8,%rbx,8),  %ymm3        /* B[i][j..j+3]                 */
        vmovupd (%r10,%rbx,8), %ymm4        /* B[k][j..j+3]                 */
        vmulpd  %ymm2, %ymm4, %ymm4         /* A[k][i]*B[k][j]              */
        vaddpd  %ymm4, %ymm3, %ymm3         /* B[i][j] += ...               */
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jb      .L_k_vec

.L_k_scalar:
        cmpq    %rsi, %rbx
        jae     .L_k_next
        vmovsd  (%r8,%rbx,8),  %xmm3
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .L_k_scalar

.L_k_next:
        leaq    (%r10,%rsi,8), %r10         /* next row of B                */
        leaq    (%rax,%rdi,8), %rax         /* next A[k][i]  (+8*m)         */
        decq    %r11
        jne     .L_k

.L_scale:
        xorl    %ebx, %ebx
        cmpq    %r12, %rbx
        jae     .L_scale_scalar

        .p2align 4
.L_scale_vec:
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3         /* alpha * B[i][j]              */
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jb      .L_scale_vec

.L_scale_scalar:
        cmpq    %rsi, %rbx
        jae     .L_row_next
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .L_scale_scalar

.L_row_next:
        leaq    (%r8,%rsi,8), %r8           /* next row of B (+8*n)         */
        leaq    1(%rcx,%rdi), %rcx          /* (i+1)*m + (i+1)              */
        incq    %r9
        jmp     .L_row

.L_done:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
